# Laptop health

Open the system popup for current homelab state. The Laptop health dashboard
in Grafana shows history. The desktop watcher checks every ten minutes.
An unavailable data source means unknown. CI status covers recent pipelines
in the laptop and homelab repositories.

## Cache

The lookup hit rate counts HTTP 200 responses among 200 and 404 narinfo GETs
from the reserved laptop IPs or the shared NetBird gateway with the mobile
suffix. Nix sends this generic User-Agent suffix to all HTTP destinations.
It is a measurement hint only. Local store hits and client metadata cache
hits never reach nginx.

The weekly AC-powered laptop-cache-audit measures a different quantity.
It probes the latest realized direnv profiles using HEAD, de-duplicates store
paths and reports uncompressed NAR bytes. Only aggregate totals enter the
journal. Run laptop-cache-audit locally for project and miss details.
Use its --plan output to review replacements for config/ci/laptop-cache-paths.txt
in homelab. Review the full closure against cache.nixos.org before shipping.
The publisher fetches signed public paths only, up to 5 GiB per warming pass.
Removing a root stops future warming. Existing cache entries expire separately.

## Regressions

Five-minute samples stay local for up to 30 days. The detector compares six
recent readings with at least twelve from the last comparable generation,
matching power source and load in bands of three. Both relative and absolute
increases must hold for the median. Suspend drain needs two sleeps of at least
30 minutes. Sleep and successful local just switch durations use three to ten
prior observations from other generations. Switch time includes activation.
Workload, charging during sleep and rebuild scope can affect comparisons.
Check the generation and surrounding metrics before deciding to roll back.

Backup age measures the last successful job. Restore drills test a selected
file. Neither guarantees every file is recoverable.
