# Laptop performance

## Keep the desktop responsive

Use `background-build COMMAND [ARG ...]` for CPU-heavy local tools that can yield to interactive work. It runs the command in the existing systemd user background slice with nice 10 and I/O weight 10. It keeps the working directory, terminal, environment and exit status.

`background-build --efficiency just check-changed` also restricts the command and its ordinary children to the kernel's efficiency CPU list. This trades throughput for foreground latency under sustained load. Processes started through separate services, including Nix daemon builders, keep their own scheduling policy. Use the normal repo recipes for activation and delivery.

## Measure the tradeoff

Use a consistent AC profile, display mode and workload. Run from the repository root. Keep JSON Lines output outside the checkout.

```fish
python3 checks/laptop-bench.py --windows 3
python3 checks/laptop-bench.py --workers 12 --windows 12
for group in all atom core core atom all
    python3 checks/laptop-bench.py --workers 8 --cores $group --windows 2
end
```

The first command samples interactive Fish startup without load. The second checks for a sustained power drop. The last compares unrestricted, efficiency and performance CPUs in both orders. Only compression threads receive affinity and optional `--nice 10`. The foreground process retains its normal scheduling. Fish startup includes the local interactive configuration. It does not measure compositor latency.

Each five-second window counts completed 256 KiB compression blocks. Compare median and p95 startup times alongside block counts, package temperature, fan RPM, CPU pressure and the MMIO long-term power limit. A lower limit can reduce throughput without increasing the package thermal throttle timer. Match power limits and check competing jobs before comparing results. The benchmark samples the existing power profile and stops on observed source or profile changes.

## Diagnose the 15 W limit

On the UX3404VC, the firmware's GPU Performance table assigns SEN4 a 60 C trip and a 15 W lower bound. Compare `sen4_max_c`, `pl1_min_w` and `gpu_runtime_states` over at least 90 seconds. A drop can persist after the sensor cools. Match starting temperatures, external displays and GPU workloads between runs. The PCI runtime status is readable without polling the GPU with nvidia-smi.

Check GPU sleep, offload, return to idle and suspend/resume separately. A successful build or a suspended PCI device alone cannot establish that the previous GPU resume failure is resolved.

## Check Nix separately

`just eval laptop` measures system evaluation. `just build laptop` may reuse an existing closure. Record the build plan and cache status before interpreting wall time. To compare actual compiler work with the same source and inputs, use the local seg6-ws package after its output and build inputs are available. Check for missing inputs first to avoid measuring downloads or a toolchain rebuild.

```fish
set drv (nix eval --raw --no-write-lock-file .#nixosConfigurations.laptop.pkgs.seg6-ws.drvPath)
for cores in 8 4 4 8
    time nix build --no-link --offline --rebuild --max-jobs 1 --cores $cores "$drv^out"
end
```

This checks reproducibility and measures one Go package. It does not establish the optimal number of simultaneous full-system builds.
