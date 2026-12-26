# dev-python/rq

Kept at 2.12.0 for `www-apps/netbox`, which requires `rq<3.0`. ::gentoo
removed 2.12.0 on 2026-11-28 and only has 3.x.

NetBox sets the limit because rq 3.0 changed the signature of
`Worker.monitor_work_horse()`, which breaks its tests. Its `requirements.txt`
pins 2.12.0. Do not bump this to 3.x to match ::gentoo.

Drop the package once NetBox's `base_requirements.txt` allows rq 3 and the
`<dev-python/rq-3.0` dependency is gone from the netbox ebuilds.
