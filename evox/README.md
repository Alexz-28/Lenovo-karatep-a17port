# Evolution X (cnb) for Lenovo K6 Note (karatep_mainline), CI

Adapted from https://github.com/mohamed4k-1/los24 (CI scripts, local manifest, workflow for
LineageOS 24.0 on mainline Linux 7.1.3 + lk2nd). All credit for the mainline device/kernel trees and
the Actions build setup goes to mohamed4k-1 and the me-cafebabe-aosp-mainline project.

What is different here:
- `repo init` uses `Evolution-X/manifest` (branch `cnb`, Android 17; `cnb-q2` is QPR2) instead of LineageOS.
  Evolution X's manifest is based on `lineage-24.0` and keeps its vendor tree at `vendor/lineage`
  and the `lineage_<device>` product naming, so the Lineage-style karatep device tree is used unchanged.
- The seven Lineage-only docs/website repos were dropped from the pruning list (not present in Evolution X's manifest).
- Default build target is `bootimage` as a cheap first check (sync + lunch + kernel/boot image).
Untested on hardware.
