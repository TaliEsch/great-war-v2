# Metz · the first advance

## Interface
`approaches.json` holds `road, end, distance, tip width` for the [common field recipe](../production.md).

## Invariants
R06 starts just beyond the captured edge. It does not meet an old road. Ease both the surface and the ruts over 510 world units to a six-unit tip. Preserve the [other inherited approaches](../../workers/W103-report.md).

## Side effects
None. Offline layout data only, not an editor save.
