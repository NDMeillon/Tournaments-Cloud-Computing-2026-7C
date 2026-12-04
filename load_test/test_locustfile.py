"""Offline contract tests: fake HTTP responses, no application traffic."""

from locustfile import ScenarioFailed, TournamentUser

import unittest
from itertools import combinations
from types import SimpleNamespace
from unittest.mock import patch
from uuid import uuid4

from locust.env import Environment
from locust.exception import StopUser


class Response:
    def __init__(self, status=200, document=None, location=None):
        self.status_code = status
        self.document = document
        self.headers = {"Location": location} if location is not None else {}
        self.error = None

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False

    def json(self):
        return self.document

    def failure(self, error):
        self.error = error


def knockout_pair(seeds):
    size, count = 1, len(seeds)
    while size < count:
        size *= 2
    pairs = []
    for slot in range(size // 2):
        home = seeds[slot] if slot < count else None
        away = seeds[size - 1 - slot] if size - 1 - slot < count else None
        if home is None and away is None:
            continue
        pairs.append((away, None) if home is None else (home, away))
    return pairs


class ApiClient:
    """In-memory stand-in for the current TournamentServices API contract."""

    def __init__(self):
        self.teams = {}
        self.tournaments = {}
        self.groups = {}
        self.matches = {}
        self.requests = []
        self.responses = []
        self.fail_patch = False
        self.invalid_location = False
        self.corrupt_membership = False
        self.corrupt_standings = False
        self.bad_knockout = False
        self.empty_generate = False

    def request(self, method, path, **options):
        self.requests.append((method, path, options))
        response = self.respond(method, path, options.get("json"))
        self.responses.append(response)
        return response

    def respond(self, method, path, payload):
        if path in ("/health", "/metrics"):
            return Response()
        segments = path.strip("/").split("/")
        if segments[0] == "teams":
            return self.respond_teams(method, segments, payload)
        if segments[0] == "tournaments":
            return self.respond_tournaments(method, segments, payload)
        return Response(404)

    def respond_teams(self, method, segments, payload):
        if method == "POST":
            identifier = f"team-{uuid4().hex[:8]}"
            self.teams[identifier] = {"id": identifier, "name": payload["name"]}
            location = "" if self.invalid_location else f"/teams/{identifier}"
            return Response(201, location=location)
        if len(segments) == 1:
            return Response(document=list(self.teams.values()))
        return Response(document=self.teams[segments[1]])

    def respond_tournaments(self, method, segments, payload):
        if method == "POST" and len(segments) == 1:
            identifier = f"trn-{uuid4().hex[:8]}"
            self.tournaments[identifier] = {
                "id": identifier, "name": payload["name"], "format": payload["format"]}
            return Response(201, location=f"/tournaments/{identifier}")
        if len(segments) == 1:
            return Response(document=list(self.tournaments.values()))

        tournament_id = segments[1]
        if len(segments) == 2:
            return Response(document=self.tournaments[tournament_id])
        if segments[2] == "groups":
            return self.respond_groups(method, segments, payload, tournament_id)
        if segments[2] == "standings":
            return Response(document=self.standings(tournament_id))
        if segments[2] == "knockout":
            return Response(document=self.knockout(tournament_id))
        if segments[2] == "matches":
            return self.respond_matches(method, segments, payload, tournament_id)
        return Response(404)

    def respond_groups(self, method, segments, payload, tournament_id):
        if len(segments) == 3:
            if method == "POST":
                identifier = f"grp-{uuid4().hex[:8]}"
                self.groups[identifier] = {
                    "id": identifier, "name": payload["name"],
                    "tournamentId": tournament_id, "teams": []}
                location = f"/tournaments/{tournament_id}/groups/{identifier}"
                return Response(201, location=location)
            return Response(document=[
                g for g in self.groups.values() if g["tournamentId"] == tournament_id])
        group_id = segments[3]
        if len(segments) == 4:
            return Response(document=self.groups[group_id])
        if segments[4] == "teams" and method == "PATCH":
            if self.fail_patch:
                return Response(500)
            group = self.groups[group_id]
            team_ids = payload["teamIds"]
            group["teams"] = [] if self.corrupt_membership else [
                self.teams[team_id] for team_id in team_ids]
            return Response(204)
        return Response(404)

    def respond_matches(self, method, segments, payload, tournament_id):
        if len(segments) == 3:
            return Response(document=[
                m for m in self.matches.values() if m["tournamentId"] == tournament_id])
        if segments[3] == "generate":
            return Response(document=self.generate(tournament_id))
        match_id = segments[3]
        if segments[4] == "score" and method == "PATCH":
            match = self.matches[match_id]
            match["score"] = {
                "homeTeamScore": payload["homeTeamScore"],
                "visitorTeamScore": payload["visitorTeamScore"]}
            home, away = match["score"]["homeTeamScore"], match["score"]["visitorTeamScore"]
            match["winner"] = "HOME" if home > away else "VISITOR" if away > home else None
            match["isCompleted"] = True
            return Response(document=match)
        return Response(404)

    def generate(self, tournament_id):
        if self.empty_generate:
            return []
        generated = []
        for group in self.groups.values():
            if group["tournamentId"] != tournament_id:
                continue
            team_ids = [team["id"] for team in group["teams"]]
            for home, visitor in combinations(team_ids, 2):
                match = self.match(tournament_id, group["id"], 0, home, visitor)
                self.matches[match["id"]] = match
                generated.append(match)
        return generated

    @staticmethod
    def match(tournament_id, group_id, round_number, home, visitor):
        return {"id": f"mtc-{uuid4().hex[:8]}", "tournamentId": tournament_id,
                "groupId": group_id, "homeTeamId": home, "visitorTeamId": visitor,
                "score": {"homeTeamScore": 0, "visitorTeamScore": 0},
                "winner": None, "isCompleted": False, "round": round_number}

    def standings(self, tournament_id):
        tables = []
        for group in self.groups.values():
            if group["tournamentId"] != tournament_id:
                continue
            team_ids = [team["id"] for team in group["teams"]]
            rows = {team_id: {"wins": 0, "goalsFor": 0, "goalsAgainst": 0}
                    for team_id in team_ids}
            for match in self.matches.values():
                if match["tournamentId"] != tournament_id or match["round"] != 0:
                    continue
                if not match["isCompleted"] or match["groupId"] != group["id"]:
                    continue
                home, away = match["homeTeamId"], match["visitorTeamId"]
                home_goals = match["score"]["homeTeamScore"]
                visitor_goals = match["score"]["visitorTeamScore"]
                rows[home]["goalsFor"] += home_goals
                rows[home]["goalsAgainst"] += visitor_goals
                rows[away]["goalsFor"] += visitor_goals
                rows[away]["goalsAgainst"] += home_goals
                if home_goals > visitor_goals:
                    rows[home]["wins"] += 1
                elif visitor_goals > home_goals:
                    rows[away]["wins"] += 1
            names = {team["id"]: team["name"] for team in group["teams"]}
            ordered = sorted(team_ids, key=lambda team_id: (
                -rows[team_id]["wins"], -rows[team_id]["goalsFor"],
                rows[team_id]["goalsAgainst"], names[team_id].lower()))
            if self.corrupt_standings:
                ordered.reverse()
            tables.append({
                "groupId": group["id"], "groupName": group["name"],
                "table": [{"teamId": team_id, "name": names[team_id],
                           **rows[team_id]} for team_id in ordered]})
        return tables

    def knockout(self, tournament_id):
        standings = self.standings(tournament_id)
        rows = [row for table in standings for row in table["table"][:2]]
        rows.sort(key=lambda row: (-row["wins"], -row["goalsFor"],
                                   row["goalsAgainst"], row["name"].lower()))
        seeds = [row["teamId"] for row in rows]
        names = {team["id"]: team["name"] for team in self.teams.values()}
        rounds, round_number = [], 1
        while len(seeds) > 1:
            current = []
            next_seeds = []
            for home, away in knockout_pair(seeds):
                if away is None:
                    next_seeds.append(home)
                    continue
                if self.bad_knockout:
                    away = next(team for team in self.teams if team not in seeds)
                match = self.match(tournament_id, None, round_number, home, away)
                match["score"] = {"homeTeamScore": 3, "visitorTeamScore": 1}
                match["winner"] = "HOME"
                match["isCompleted"] = True
                current.append(match)
                next_seeds.append(home)
            rounds.append({"round": round_number, "matches": current})
            seeds = next_seeds
            round_number += 1
        champion = seeds[0]
        return {"teamId": champion, "name": names[champion], "rounds": rounds}


class LoadTestTests(unittest.TestCase):
    def setUp(self):
        self.environment = Environment(
            host="http://offline.invalid",
            parsed_options=SimpleNamespace(
                teams_per_tournament=8, scenario="setup"),
        )
        class OfflineTournamentUser(TournamentUser):
            host = "http://offline.invalid"

        self.user = OfflineTournamentUser(self.environment)
        self.client = ApiClient()
        self.user.client = self.client
        self.user.on_start()

    def test_complete_scenario_covers_implemented_routes_and_membership(self):
        self.user.run_tournament()
        self.assertEqual(26, len(self.client.requests))
        self.assertEqual(8, len(self.client.teams))
        self.assertEqual(1, len(self.client.tournaments))
        self.assertEqual(1, len(self.client.groups))
        assigned = [t["id"] for g in self.client.groups.values() for t in g["teams"]]
        self.assertCountEqual(self.client.teams, assigned)
        names = {options["name"] for _, _, options in self.client.requests}
        self.assertEqual(11, len(names))
        self.assertTrue(all(response.error is None for response in self.client.responses))
        self.assertTrue(all(options["timeout"] == 30 for _, _, options in self.client.requests))

    def test_scenarios_have_unique_resource_names(self):
        self.user.run_tournament()
        self.user.run_tournament()
        names = [t["name"] for t in self.client.teams.values()]
        self.assertEqual(16, len(set(names)))

    def test_tournament_uses_single_group_of_32_format(self):
        self.user.run_tournament()
        payload = next(
            options["json"] for method, path, options in self.client.requests
            if method == "POST" and path == "/tournaments"
        )
        self.assertEqual(
            {"numberOfGroups": 1, "maxTeamsPerGroup": 32},
            payload["format"],
        )

    def test_assignment_sends_team_ids_dto(self):
        self.user.run_tournament()
        payload = next(
            options["json"] for method, path, options in self.client.requests
            if method == "PATCH" and path.endswith("/teams")
        )
        self.assertEqual(8, len(payload["teamIds"]))

    def test_full_group_assigns_all_32_teams(self):
        self.user.team_count = 32
        self.user.run_tournament()
        group = next(iter(self.client.groups.values()))
        self.assertEqual(32, len(group["teams"]))

    def test_invalid_location_aborts_before_dependent_requests(self):
        self.client.invalid_location = True
        with self.assertRaises(ScenarioFailed):
            self.user.run_tournament()
        self.assertEqual(2, len(self.client.requests))
        self.assertIsNotNone(self.client.responses[-1].error)

    def test_failed_assignment_aborts_and_records_scenario_failure(self):
        self.client.fail_patch = True
        samples = []
        self.environment.events.request.add_listener(lambda **sample: samples.append(sample))
        self.user.tournament_lifecycle()
        self.assertEqual("PATCH", self.client.requests[-1][0])
        self.assertEqual(1, len(samples))
        self.assertIsInstance(samples[0]["exception"], ScenarioFailed)

    def test_corrupt_membership_is_a_failed_request(self):
        self.client.corrupt_membership = True
        with self.assertRaises(ScenarioFailed):
            self.user.run_tournament()
        self.assertIn("membership", self.client.responses[-1].error)

    def test_completed_scenario_reports_success(self):
        samples = []
        self.environment.events.request.add_listener(lambda **sample: samples.append(sample))
        self.user.tournament_lifecycle()
        self.assertIsNone(samples[0]["exception"])
        self.assertEqual("SCENARIO", samples[0]["request_type"])

    def test_invalid_group_capacity_stops_user(self):
        self.environment.parsed_options.teams_per_tournament = 33
        with self.assertLogs(level="ERROR"), self.assertRaisesRegex(StopUser, "teams=33"):
            self.user.on_start()
        self.assertEqual([], self.client.requests)

    def test_interrupted_scenario_does_not_report_success(self):
        samples = []
        self.environment.events.request.add_listener(lambda **sample: samples.append(sample))
        with patch.object(self.user, "run_tournament", side_effect=StopUser):
            with self.assertRaises(StopUser):
                self.user.tournament_lifecycle()
        self.assertEqual([], samples)


class FullScenarioTests(unittest.TestCase):
    def setUp(self):
        self.environment = Environment(
            host="http://offline.invalid",
            parsed_options=SimpleNamespace(
                teams_per_tournament=8, scenario="full"),
        )

        class OfflineTournamentUser(TournamentUser):
            host = "http://offline.invalid"

        self.user = OfflineTournamentUser(self.environment)
        self.client = ApiClient()
        self.user.client = self.client
        self.user.on_start()
        self.samples = []
        self.environment.events.request.add_listener(lambda **sample: self.samples.append(sample))

    def requests_named(self, name):
        return [r for r in self.client.requests if r[2]["name"] == name]

    def test_full_scenario_plays_to_a_champion(self):
        self.user.tournament_lifecycle()

        self.assertEqual(32, self.user.team_count)
        self.assertTrue(all(response.error is None for response in self.client.responses))
        self.assertEqual(1, len(self.requests_named(
            "POST /tournaments/{tournamentId}/matches/generate")))
        scores = self.requests_named(
            "PATCH /tournaments/{tournamentId}/matches/{matchId}/score")
        self.assertEqual(496, len(scores))
        self.assertEqual(1, len(self.requests_named("GET /tournaments/{tournamentId}/standings")))
        self.assertEqual(1, len(self.requests_named("POST /tournaments/{tournamentId}/knockout")))
        names = [(s["name"], s["exception"]) for s in self.samples]
        self.assertEqual(
            [("Round-robin schedule ready", None), ("Full tournament lifecycle", None)], names)

    def test_empty_generation_fails_scenario(self):
        self.client.empty_generate = True

        self.user.tournament_lifecycle()

        self.assertEqual([], self.requests_named(
            "PATCH /tournaments/{tournamentId}/matches/{matchId}/score"))
        self.assertEqual(["Round-robin schedule ready", "Full tournament lifecycle"],
                         [s["name"] for s in self.samples])
        self.assertTrue(all(isinstance(s["exception"], ScenarioFailed) for s in self.samples))

    def test_wrong_standings_fail_before_playoffs(self):
        self.client.corrupt_standings = True

        with self.assertRaises(ScenarioFailed):
            self.user.run_full_tournament()
        self.assertEqual("GET", self.client.requests[-1][0])
        self.assertIn("standing", self.client.responses[-1].error)

    def test_wrong_knockout_teams_fail(self):
        self.client.bad_knockout = True

        with self.assertRaises(ScenarioFailed):
            self.user.run_full_tournament()
        self.assertIn("Knockout teams", self.client.responses[-1].error)

    def test_full_scenario_ignores_team_count_option(self):
        self.environment.parsed_options.teams_per_tournament = 99
        self.user.on_start()
        self.assertEqual(32, self.user.team_count)


if __name__ == "__main__":
    unittest.main()
