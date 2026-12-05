namespace TournamentServices.Api.Options;

/// <summary>
/// Controla el camino de lectura/escritura de partidos para medir baseline vs optimizado.
/// Baseline: carga todos los partidos del torneo y filtra Round en memoria; un SaveChanges por fila.
/// Optimized: filtra Round en SQL, inserción masiva e índice compuesto (TournamentId, Round).
/// </summary>
public sealed class QueryOptimizationOptions
{
    public const string SectionName = "QueryOptimization";

    /// <summary>true = optimizado (default). false = baseline deliberadamente lento.</summary>
    public bool Enabled { get; set; } = true;
}
