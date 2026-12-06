# The inventory

`nagios/inventory/devices.yml` is the source of truth for the monitored
devices. It mirrors the IPAM at `http://10.7.99.101:8000/api/ip-addresses/`,
see the synchronisation section below.

The Nagios configuration is generated from the inventory:
`scripts/render_devices.py` writes `nagios/conf.d/network-devices.cfg`. The
generated file is committed to the repository and reaches the production
container through a pull request, like every other change of the object
configuration.

## Top level keys

| Key | Meaning |
| --- | --- |
| `schema_version` | the version of the structure, currently 1 |
| `devices` | the device list |

## The device fields

| Field | Meaning |
| --- | --- |
| `id` | the host name in Nagios, the `dns_name` of the IPAM record |
| `alias` | the description shown in the web interface |
| `kind` | `network` or `camera`, cameras receive ICMP only |
| `vendor` | `cisco`, `mikrotik` or `hikvision`, selects the host template |
| `address` | the address Nagios polls |
| `enabled` | whether the checks of the device run |
| `snmp_profile` | the SNMP credential profile, currently one shared read-only community |
| `ipam_address` | the address the IPAM reports, kept for comparison |
| `ipam_tags` | the IPAM tags of the record, the audit trail of the hostgroup classification |
| `hostgroups` | the Nagios hostgroups the device belongs to |

## The hostgroups

The classification follows the tags of the IPAM record:

| Tags | Hostgroup |
| --- | --- |
| every network device | `network_devices`, the umbrella group |
| `cisco` + `router` | `cisco_routers` |
| `cisco` + `switch` | `cisco_switches` |
| `mikrotik` + `router` | `mikrotik_routers` |
| `mikrotik` + `WI-FI` | `mikrotik_wifi_caps` |
| `camera`, `hikvision`, `ip-camera` | `ip_cameras`, and only this group |

Records tagged `pc` are workstations and are not monitored.

## The rendering rules

`scripts/render_devices.py` applies the same rules as the reference project:

- **A device with an address becomes a host object.** The hostgroups of the
  device get their member this way, and the groups become visible in the
  web interface.
- **A device that is not enabled keeps its host object with
  `active_checks_enabled 0`.** It is known to the core but is not checked.
  The note of the host says that its checks are not enabled yet.
- **A device without an address is not rendered at all.** Nagios requires an
  address for a host.

The script rejects the inventory when an enabled device has no address, an
unknown kind or no hostgroup, when a device references an undefined
hostgroup, or when a host name is used twice.

## The checks of a new device

An enabled device gets the ICMP host check of its template in the first
iteration. The SNMP checks of the router were confirmed with an SNMP walk on
the device, and the same verification has to happen on every new device
before its SNMP checks are added, see the skill `cisco-device-monitoring`:
never invent OIDs, walk the device first.

## The synchronisation

The IPAM is the source of the device list, the inventory is its reviewed
mirror. Run on the server:

```bash
cd ~/HMD621_monitoring
python3 scripts/sync_ipam.py
```

The script prints the devices by hostgroup and the differences against the
inventory. Exit code 0 means the inventory is up to date, exit code 1 means
it differs, exit code 2 means the IPAM could not be read.

Devices missing from the inventory are emitted as YAML fragments, disabled
by default:

```bash
python3 scripts/sync_ipam.py --emit >> nagios/inventory/devices.yml
python3 scripts/render_devices.py
```

Review the diff, remove the fragments you do not want, then commit both
files and open a pull request. The pipeline validates the generated
configuration with `nagios -v`.

A device becomes active when its `enabled` switches to true after its address
is approved and its reachability from the monitoring host is confirmed.

## The monitored address of rtr1.academy

The IPAM reports `10.5.5.2` for `rtr1.academy` while the monitoring uses
`10.7.0.101`. The router answers on both addresses, so the inventory keeps
the monitored address in `address` and the IPAM address in `ipam_address`.
The synchronisation compares `ipam_address` and lists a differing `address`
as a note, not as a difference.
