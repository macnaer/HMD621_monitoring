---
name: ipam-inventory
description: Use when adding or changing monitored devices, hostgroups, or the device inventory of the HMD621 monitoring repository, including the IPAM synchronisation with scripts/sync_ipam.py, the rendering with scripts/render_devices.py, and the rules for enabling a device. Covers the inventory format, the hostgroup classification, and the generated file nagios/conf.d/network-devices.cfg.
---

# IPAM inventory

The IPAM at `http://10.7.99.101:8000/api/ip-addresses/` is the source of the
network devices. The reviewed mirror is `nagios/inventory/devices.yml`, the
Nagios configuration is generated from it into
`nagios/conf.d/network-devices.cfg`. The details are in `docs/inventory.md`.

## Workflow

| Step | Command |
|---|---|
| Report the IPAM against the inventory | `python3 scripts/sync_ipam.py` |
| Emit the missing devices, disabled by default | `python3 scripts/sync_ipam.py --emit >> nagios/inventory/devices.yml` |
| Render the configuration | `python3 scripts/render_devices.py` |
| Check the generated file for drift | `python3 scripts/render_devices.py --check` |

The workflow runs on the server. The IPAM is reachable from there only.

## Rules

- Never edit `nagios/conf.d/network-devices.cfg` by hand. Change the
  inventory and render again.
- The inventory and the generated file are committed together and reach the
  production container through a pull request, like every other change of
  the object configuration.
- The hostgroups follow the IPAM tags: `cisco+router` is `cisco_routers`,
  `cisco+switch` is `cisco_switches`, `mikrotik+router` is
  `mikrotik_routers`, `mikrotik+WI-FI` is `mikrotik_wifi_caps`, camera tags
  put the device into `ip_cameras` only, every network device also carries
  `network_devices`. Records tagged `pc` are workstations and are never
  monitored.
- A device from the `--emit` fragment starts disabled. It becomes enabled
  only after its address is approved and its reachability from the
  monitoring host is confirmed.
- An enabled device gets the ICMP host check of its template first. Its SNMP
  checks are added after an SNMP walk confirmed the OIDs on that device, see
  the skill `cisco-device-monitoring`. Never invent OIDs.
- The router `rtr1.academy` monitors `10.7.0.101` while the IPAM reports
  `10.5.5.2`. Both addresses are kept: `address` for the monitoring,
  `ipam_address` for the comparison.

## Validation

- `scripts/render_devices.py` rejects an enabled device without address,
  without hostgroup or with an unknown kind, an undefined hostgroup, and a
  host name used twice.
- The pipeline validates the generated configuration with `nagios -v` in a
  throwaway container.
