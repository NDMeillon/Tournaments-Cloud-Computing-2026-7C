"""Load-test the tournament APIs.

The default ``setup`` scenario creates teams, a tournament and its group. The ``full``
scenario fills the group with 32 teams, generates the round robin, scores every match,
checks standings, and plays the knockout through to a champion.

The script matches the API implemented in ``TournamentServices``:

* ``Location`` headers are paths (``/teams/{id}``), not bare ids.
* Team assignment sends the ``AssignTeamsDto`` shape, ``{"teamIds": [...]}``.
* Round-robin matches carry ``Round == 0`` and are created by
  ``POST /tournaments/{id}/matches/generate``.
* Scores are updated with ``PATCH /tournaments/{id}/matches/{matchId}/score`` and
  return the updated match with ``200``.
* Standings are grouped (``GroupStandingDto``) and the knockout is started with
  ``POST /tournaments/{id}/knockout``, which advances the top two teams per group.
"""

import logging
import os
from argparse import ArgumentTypeError
from time import perf_counter
from uuid import uuid4

from locust import HttpUser, between, events, task
from locust.exception import StopUser


SCENARIOS = ("setup", "full")
REQUEST_TIMEOUT_SECONDS = float(os.environ.get("LOCUST_REQUEST_TIMEOUT_SECONDS", "30"))

# The API accepts any positive format, but the world-cup flow uses one full group here.
NUMBER_OF_GROUPS = 1
MAX_TEAMS_PER_GROUP = 32
ROUND_ROBIN_MATCHES = MAX_TEAMS_PER_GROUP * (MAX_TEAMS_PER_GROUP - 1) // 2
# MatchDelegate.PlayKnockoutAsync advances the top two teams of every group.
PLAYOFF_TEAMS_PER_GROUP = 2

MATCHES_NAME = "GET /tournaments/{tournamentId}/matches"
GENERATE_MATCHES_NAME = "POST /tournaments/{tournamentId}/matches/generate"
SCORE_NAME = "PATCH /tournaments/{tournamentId}/matches/{matchId}/score"
STANDINGS_NAME = "GET /tournaments/{tournamentId}/standings"
KNOCKOUT_NAME = "POST /tournaments/{tournamentId}/knockout"


def positive_integer(value):
    number = int(value)
    if number < 1:
        raise ArgumentTypeError("must be a positive integer")
    return number


@events.init_command_line_parser.add_listener
def add_options(parser):
    parser.add_argument("--teams-per-tournament", type=positive_integer, default=8,
                        help="Teams per tournament in the setup scenario (1-32)")
    parser.add_argument("--scenario", choices=SCENARIOS, default="setup",
                        help="setup: create and fill the group; full: also play the "
                             "whole tournament with 32 teams")


class ScenarioFailed(Exception):
    """A failed request or contract check; do not issue dependent requests."""


class TournamentUser(HttpUser):
    wait_time = between(1, 3)

    def on_start(self):
        options = self.environment.parsed_options
        self.scenario = getattr(options, "scenario", "setup")
        self.team_count = getattr(options, "teams_per_tournament", 8)
        if self.scenario == "full":
            # The round robin only has the full schedule when the group is full.
            self.team_count = MAX_TEAMS_PER_GROUP
        elif not 1 <= self.team_count <= MAX_TEAMS_PER_GROUP:
            message = (
                f"Invalid tournament configuration: teams={self.team_count}. "
                f"Require between 1 and {MAX_TEAMS_PER_GROUP} teams (one group). "
                "Try --teams-per-tournament 8 "
                "(or set this value in the Locust web UI)."
            )
            logging.error(message)
            raise StopUser(message)

    def request(self, method, path, name, status=200, payload=None, validate=None):
        with self.client.request(
            method, path, name=name, json=payload, timeout=REQUEST_TIMEOUT_SECONDS,
            catch_response=True, allow_redirects=False,
        ) as response:
            try:
                if response.status_code != status:
                    raise ValueError(f"Expected HTTP {status}, got {response.status_code}")
                return validate(response) if validate else None
            except (ValueError, TypeError, KeyError) as error:
                response.failure(str(error))
                raise ScenarioFailed(f"{name}: {error}") from error

    def create(self, path, name, payload):
        def identifier(response):
            # The API returns a Location path such as /teams/team-1a2b3c4d.
            location = response.headers.get("Location", "").rstrip("/")
            value = location.rsplit("/", 1)[-1]
            if not value:
                raise ValueError("Missing Location header")
            return value

        return self.request("POST", path, name, 201, payload, identifier)

    @staticmethod
    def object_validator(expected):
        def validate(response):
            document = response.json()
            if not isinstance(document, dict):
                raise ValueError("Expected a JSON object")
            for key, value in expected.items():
                if document.get(key) != value:
                    raise ValueError(f"Unexpected {key} in response")
            return document

        return validate

    @staticmethod
    def list_validator(expected_ids):
        def validate(response):
            documents = response.json()
            if not isinstance(documents, list) or any(
                not isinstance(document, dict) for document in documents
            ):
                raise ValueError("Expected a JSON array of objects")
            actual = {document.get("id") for document in documents}
            if not set(expected_ids).issubset(actual):
                raise ValueError("Created resources missing from listing")
            return documents

        return validate

    @task
    def tournament_lifecycle(self):
        started = perf_counter()
        error = None
        try:
            if self.scenario == "full":
                self.run_full_tournament()
            else:
                self.run_tournament()
        except ScenarioFailed as failure:
            error = failure
        # An interrupted/killed user must not report an incomplete scenario as successful.
        name = "Full tournament lifecycle" if self.scenario == "full" else "Tournament lifecycle"
        self.environment.events.request.fire(
            request_type="SCENARIO", name=name,
            response_time=(perf_counter() - started) * 1000,
            response_length=0, exception=error, context=self.context(),
        )

    def run_tournament(self):
        self.request("GET", "/health", "GET /health")
        run_id = uuid4().hex
        teams = []
        for index in range(self.team_count):
            name = f"load-{run_id}-team-{index}"
            team_id = self.create("/teams", "POST /teams", {"name": name})
            teams.append(team_id)
            self.request(
                "GET", f"/teams/{team_id}", "GET /teams/{teamId}",
                validate=self.object_validator({"id": team_id, "name": name}),
            )
        self.request("GET", "/teams", "GET /teams", validate=self.list_validator(teams))

        tournament_name = f"load-{run_id}"
        tournament_id = self.create("/tournaments", "POST /tournaments", {
            "name": tournament_name,
            "format": {
                "numberOfGroups": NUMBER_OF_GROUPS,
                "maxTeamsPerGroup": MAX_TEAMS_PER_GROUP,
            },
        })
        self.request(
            "GET", "/tournaments", "GET /tournaments",
            validate=self.list_validator([tournament_id]),
        )

        group_path = f"/tournaments/{tournament_id}/groups"
        group_name = f"load-{run_id}-group"
        group_id = self.create(
            group_path, "POST /tournaments/{tournamentId}/groups", {"name": group_name},
        )
        path = f"{group_path}/{group_id}"
        self.request(
            "GET", path, "GET /tournaments/{tournamentId}/groups/{groupId}",
            validate=self.object_validator({"id": group_id, "name": group_name}),
        )
        self.request(
            "PATCH", f"{path}/teams",
            "PATCH /tournaments/{tournamentId}/groups/{groupId}/teams",
            status=204, payload={"teamIds": teams},
        )

        def group_with_teams(response):
            document = self.object_validator({"id": group_id})(response)
            members = document.get("teams")
            if not isinstance(members, list) or any(not isinstance(t, dict) for t in members):
                raise ValueError("Expected a teams array")
            actual = [team.get("id") for team in members]
            if len(actual) != len(teams) or set(actual) != set(teams):
                raise ValueError("Group membership does not match assigned teams")

        self.request(
            "GET", path, "GET /tournaments/{tournamentId}/groups/{groupId}",
            validate=group_with_teams,
        )
        self.request(
            "GET", group_path, "GET /tournaments/{tournamentId}/groups",
            validate=self.list_validator([group_id]),
        )
        self.request("GET", "/metrics", "GET /metrics")
        return tournament_id, teams

    def run_full_tournament(self):
        tournament_id, teams = self.run_tournament()
        base = f"/tournaments/{tournament_id}"
        round_robin = self.generate_round_robin(base, teams)

        # The team created first beats every later one, so the final table is fully predictable.
        rank = {team_id: index for index, team_id in enumerate(teams)}
        for match in round_robin:
            self.score(base, match, home_wins=rank[match["homeTeamId"]] < rank[match["visitorTeamId"]])
        self.request(
            "GET", f"{base}/standings", STANDINGS_NAME,
            validate=self.standings_validator(teams),
        )
        self.request(
            "POST", f"{base}/knockout", KNOCKOUT_NAME,
            validate=self.champion_validator(teams),
        )

    def generate_round_robin(self, base, teams):
        """Creates the round robin synchronously and reports the generation latency."""
        started = perf_counter()
        try:
            matches = self.request(
                "POST", f"{base}/matches/generate", GENERATE_MATCHES_NAME,
                validate=self.match_list_validator(),
            )
            round_robin = [m for m in matches if m["round"] == 0]
            self.check_round_robin(round_robin, teams)
        except ScenarioFailed as failure:
            self.report_schedule_wait(started, failure)
            raise
        self.report_schedule_wait(started, None)
        return round_robin

    def report_schedule_wait(self, started, error):
        self.environment.events.request.fire(
            request_type="SCENARIO", name="Round-robin schedule ready",
            response_time=(perf_counter() - started) * 1000,
            response_length=0, exception=error, context=self.context(),
        )

    @staticmethod
    def check_round_robin(matches, teams):
        pairs = {frozenset((m["homeTeamId"], m["visitorTeamId"])) for m in matches}
        if len(matches) != ROUND_ROBIN_MATCHES or len(pairs) != ROUND_ROBIN_MATCHES:
            raise ScenarioFailed(
                f"Expected {ROUND_ROBIN_MATCHES} unique round-robin matches, got {len(matches)}")
        if set().union(*pairs) != set(teams):
            raise ScenarioFailed("Round-robin teams do not match the group")

    def score(self, base, match, home_wins):
        winner, loser = 3, 1
        payload = {
            "homeTeamScore": winner if home_wins else loser,
            "visitorTeamScore": loser if home_wins else winner,
        }

        def validate(response):
            document = response.json()
            if not isinstance(document, dict) or document.get("id") != match["id"]:
                raise ValueError("Score response does not match the match")
            if document.get("isCompleted") is not True:
                raise ValueError("Score update did not complete the match")
            return document

        self.request(
            "PATCH", f"{base}/matches/{match['id']}/score", SCORE_NAME,
            status=200, payload=payload, validate=validate,
        )

    @staticmethod
    def match_list_validator():
        def validate(response):
            matches = response.json()
            if not isinstance(matches, list) or any(not isinstance(m, dict) for m in matches):
                raise ValueError("Expected a JSON array of matches")
            for match in matches:
                for key in ("id", "homeTeamId", "visitorTeamId", "round", "isCompleted", "score"):
                    if key not in match:
                        raise ValueError(f"Match missing {key}")
            return matches

        return validate

    @staticmethod
    def standings_validator(teams):
        last = len(teams) - 1

        def validate(response):
            standings = response.json()
            if not isinstance(standings, list) or len(standings) != NUMBER_OF_GROUPS:
                raise ValueError(f"Expected {NUMBER_OF_GROUPS} group standings")
            rows = standings[0].get("table")
            if not isinstance(rows, list) or len(rows) != len(teams):
                raise ValueError(f"Expected {len(teams)} standings")
            for index, (row, team_id) in enumerate(zip(rows, teams)):
                wins = last - index
                actual = (row.get("teamId"), row.get("wins"),
                          row.get("goalsFor"), row.get("goalsAgainst"))
                # Team i beats every later team 3-1 and loses to every earlier one 1-3.
                if actual != (team_id, wins, 3 * wins + index, wins + 3 * index):
                    raise ValueError(f"Unexpected standing at rank {index + 1}")
            return standings

        return validate

    def champion_validator(self, teams):
        match_list = self.match_list_validator()

        def validate(response):
            document = response.json()
            if not isinstance(document, dict):
                raise ValueError("Expected a JSON object")
            rounds = document.get("rounds")
            if not isinstance(rounds, list) or not rounds:
                raise ValueError("Expected knockout rounds")
            first = rounds[0]
            matches = first.get("matches")
            if not isinstance(matches, list):
                raise ValueError("Expected knockout matches")
            match_list(SimpleResponse(matches))
            qualifiers = teams[:PLAYOFF_TEAMS_PER_GROUP]
            if len(matches) != 1:
                raise ValueError("Expected one knockout match for a single group")
            actual = {matches[0].get("homeTeamId"), matches[0].get("visitorTeamId")}
            if actual != set(qualifiers):
                raise ValueError("Knockout teams do not match the top of the standings")
            if document.get("teamId") not in qualifiers:
                raise ValueError("Champion is not a qualifier")
            return document

        return validate


class SimpleResponse:
    """Adapter so validators can inspect already-decoded JSON."""

    def __init__(self, document):
        self.document = document

    def json(self):
        return self.document
