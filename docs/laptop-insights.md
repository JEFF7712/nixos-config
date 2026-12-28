# Laptop health

Open the home popup in the bar for current homelab state. The Laptop health dashboard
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

## Adaptive warming and networking

The NAS logs the first 12 characters of each laptop narinfo lookup hash.
The weekly audit matches seven days of repeat misses to local public project
dependencies, ranks by frequency times NAR size and sends up to 32 roots
through the documents Syncthing folder. The extra 1 GiB budget includes all
references. The NAS checks upstream signatures and needs over 8 GiB free.
The hourly importer ignores unchanged plans and plans older than 14 days.
Rotation drops cold roots from the request list. It never deletes shared NARs.
The original 5 GiB bootstrap list is independent.

The network timer updates the Nix include in /run every two minutes. New
clients prefer the NAS at home, cache.nixos.org on NetBird, and omit the NAS
on metered or unknown routes. Existing Nix processes may retain their settings.
Home Wi-Fi uses split DNS. Backup, drill, security and audit work requires AC
and an unmetered route home. A skipped calendar event waits for the next run.
Use laptop-cache-audit --benchmark with a public store path to compare the first
MiB of a NAR from both caches. This sends its hash to both services.

## Generation and health checks

laptop-ops canary checks the session every 15 minutes. The JSON report in
~/.local/state/laptop-health/canary.json records null when a check cannot run.
The PRIME probe avoids waking a sleeping GPU. Webcam and face checks verify
devices and PAM configuration only. Resume needs a real sleep. A pending
kernel change can cause NVIDIA user space to disagree with the loaded module.
No automatic rollback, unlock, suspend or reboot occurs.

The desktop digest groups active warnings and critical alerts. Inspect opens
the failed pipeline, local incident details or Grafana. Acknowledge suppresses
the same set locally for six hours. Recheck reruns the laptop probes.
Neither action silences shared alerts.

## Homelab worker and dependency review

Every 15 minutes the worker checks for AC power, an unmetered route to the
homelab, a one-minute load average at most two and temperatures under 80 C
package and 58 C SEN4. Screen locks and idle inhibitors have no effect.
It fetches main
without touching the checkout and builds the allowlisted checks in
config/ci/laptop-jobs.txt once per commit, one at a time with two cores.
It cancels its Nix client on loss of AC power, heat or network changes.
A daemon build shared with another client can continue. Results go to Loki
and Grafana. The worker has no cache signing key or inbound SSH listener and
cannot approve CI or deploy a host.

Weekly Vulnix reports live under ~/.local/state/laptop-health in
laptop-security.json and nas-security.json. They include direct inputs whose
locked source dates exceed 90 days, advisory links and matching package
versions from the other repository's nixpkgs pin when available. Review
upstream fixes and backports before updating. NAS names come from the
running closure without patch metadata. Counts are candidates, and a
different version alone does not establish a fix.

Activation matches the running system to the comin or local system profile.
Only matching generations in the same profile form a baseline. Samples
from before profile tracking stay out of the comparison.
