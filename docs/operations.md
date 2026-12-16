# Operations

## Alerts

| Alert | Severity | Fires when | First step |
|---|---|---|---|
| `OctodnsSyncFailed` | warning | An `octodns-*` Job failed within `alerts.failedWindowSeconds` (900 s). | Read the Job log. |
| `OctodnsSyncStale` | critical | A CronJob's last success is older than `alerts.staleSeconds` (900 s), for 5 minutes. | Check whether it is suspended, failing or not scheduled. |
| `OctodnsSyncNeverSucceeded` | critical | A CronJob was scheduled but has never succeeded, for `staleSeconds`. | Read the Job logs. |

A suspended CronJob also fires `OctodnsSyncStale` once its last success is old enough; silence the
alert while a job is suspended on purpose.

## Common sync failures

| Log message | Cause | Fix |
|---|---|---|
| `DuplicateRecordException` | The same name and type exists in admin and in managed. | Delete the copy in the admin server (Poweradmin). |
| `TooMuchChange` | The plan updates or deletes more than the safety threshold (30 % by default). | Check the plan in the log; if it is intended, run the sync once by hand with `--force`. |
| `RootNsChange` | The plan would change the apex NS records. | Fix `pdnsPrimary.nameservers`/`nsTtl`, or the source records. |
| connection errors to `*-api` | A PowerDNS server is down or restarting. | The next run retries; check the StatefulSet. |

Run a sync by hand without changing anything (plan only):

```bash
kubectl -n dns-system create job octodns-public-plan --from=cronjob/octodns-public \
  --dry-run=client -o yaml \
  | sed 's/- --doit//' | kubectl apply -f -
kubectl -n dns-system logs -f job/octodns-public-plan
kubectl -n dns-system delete job octodns-public-plan
```

## Checking the served data

```bash
# through the load balancer
dig @192.0.2.53 www.example.com A +dnssec
# zone state on the primary and on one serve replica
kubectl -n dns-system exec pdns-primary-0 -c pdns -- pdnsutil zone list-all
kubectl -n dns-system exec deploy/pdns-serve -c pdns -- \
  sdig 127.0.0.1 5353 example.com SOA
```

A serve replica lags the primary by at most the SOA refresh interval. Compare the SOA serials of
the primary and the replicas to see whether transfers work.

## Adding a zone

1. Add it to `pdnsPrimary.zones` and `pdnsServe.zones` (and `pdnsManaged.zones` if the cluster
   writes it), and to the octoDNS configs.
2. `helm upgrade`. The ConfigMap checksums change, so the PowerDNS pods restart and their init
   containers create the zone; `pdns-serve` replicas roll one at a time.
3. Delegate the zone or, for a public zone, create it at the provider and set the NS records at the
   registrar.

## Upgrading

- `pdns-serve` replicas keep their data in `emptyDir` and re-transfer all zones after a restart;
  the rolling update keeps at least one replica serving.
- The single-replica StatefulSets (`pdns`, `pdns-managed`, `pdns-primary`) restart in place. Writes
  fail for a few seconds; ExternalDNS, cert-manager and octoDNS retry on their next run.
- Read the [Changelog](changelog.md) before a major version.

## Backups

The LMDB volumes of `pdns`, `pdns-managed` and `pdns-primary` and the Poweradmin PVC hold the
state. The primary can be rebuilt from the sources by octoDNS, except its DNSSEC keys (see
[DNSSEC](dnssec.md)). The admin server holds the only copy of hand-made records: back it up, for
example with a nightly zone export.
