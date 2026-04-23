# Architecture

## Diagram

```mermaid
flowchart TB
    user([User / Client])

    subgraph edge[Edge]
      cdn[Cloud CDN]
      armor[Cloud Armor<br/>WAF + rate limit]
      lb[Global HTTPS LB<br/>Managed SSL]
    end

    subgraph gcp[GCP Project]
      subgraph vpc[VPC - private]
        connector[Serverless VPC<br/>Access Connector]
      end

      run[Cloud Run v2<br/>min=0, max=10<br/>concurrency=80]
      sm[Secret Manager<br/>MONGO_URI, JWT_KEY]
      ar[Artifact Registry<br/>container images]

      subgraph obs[Observability]
        logs[Cloud Logging]
        mon[Cloud Monitoring]
        trace[Cloud Trace]
        err[Error Reporting]
      end
    end

    subgraph atlas[MongoDB Atlas - same region]
      mongo[(M10 Replica Set<br/>3 nodes)]
    end

    subgraph cicd[CI/CD]
      gha[GitHub Actions]
    end

    user --> cdn --> armor --> lb --> run
    run -- reads at startup --> sm
    run -- egress --> connector
    connector -- VPC peering --> mongo
    run -- stdout/metrics --> obs
    gha -- Workload Identity Federation --> ar
    ar --> run
```

## Key choices

### 1. Compute — Cloud Run

**Chosen** over GKE and Compute Engine.

| Option | Verdict | Reason |
|---|---|---|
| **Cloud Run** | ✅ Pick | Scales to zero, concurrency-based autoscaling, no cluster to run, revisions + traffic splitting built in. |
| GKE Standard | ❌ | Fixed ~$73/mo control-plane cost, node management overhead. Overkill for a single stateless service. |
| GKE Autopilot | ⚠️ Later | Reasonable once you have 3+ services or need sidecars/service mesh. |
| Compute Engine | ❌ | 24/7 VM billing, you own patching, scaling, health checks. No auto-scale without MIGs. |

**Settings**: `min_instances=0`, `max_instances=10`, `cpu=1`, `memory=512Mi`, `concurrency=80`. Bump `min_instances` to 1 if cold start latency matters for your SLO.

### 2. Database — MongoDB Atlas

**Chosen** over self-hosted Mongo on GCE.

- M10 tier (~$60/mo) gives a real 3-node replica set, automated backups, point-in-time recovery, and TLS by default.
- Self-hosting means *you* own replica-set config, backups, version upgrades, and failover drills — not a good use of a startup's time.
- **VPC peering / Private Endpoint** between Atlas and your GCP VPC keeps traffic off the public internet. IP allowlists alone are not sufficient.
- Atlas DB user scoped to a single database with `readWrite` only; no admin credentials in the app.

### 3. Networking

- **Single VPC**, one private subnet per region. No public IPs on anything except the load balancer.
- **Serverless VPC Access connector** lets Cloud Run reach the peered Atlas range. Without this, Cloud Run egresses over the public internet.
- **Global External HTTPS Load Balancer** terminates TLS with a Google-managed cert, routes to a **Serverless NEG** pointing at Cloud Run.
- **Cloud Armor** policy attached to the LB backend: OWASP preconfigured WAF rules + a simple per-IP rate limit.
- **Cloud CDN** enabled on the LB backend for any cacheable responses — pennies of savings per GB but basically free to turn on.

### 4. Secrets & IAM

- **Secret Manager** holds `MONGO_URI`, JWT signing keys, and any third-party API keys. Cloud Run mounts them as env vars at deploy time; they are not baked into container images and not in env files.
- **One service account per Cloud Run service.** Roles granted:
  - `roles/secretmanager.secretAccessor` on specific secrets only (not project-wide)
  - `roles/logging.logWriter`, `roles/monitoring.metricWriter`, `roles/cloudtrace.agent`
- No project-level `roles/editor` or `roles/owner` bindings on service accounts.
- **Workload Identity Federation** for GitHub Actions → GCP. Removes the need to store a long-lived service-account JSON key as a GitHub secret (a real leakage risk).
- Atlas DB user is distinct from any Atlas admin credential.

### 5. Observability

Kept native to GCP — Datadog / New Relic aren't worth the price at this stage.

| Layer | Tool |
|---|---|
| Logs | **Cloud Logging** — Cloud Run sends stdout automatically. App emits structured JSON so fields are queryable. 30-day retention bucket to cap cost. |
| Metrics | **Cloud Monitoring** dashboard: request rate, latency p50/p95/p99, error rate, instance count, Atlas connection count (via Atlas → GCP metrics integration). |
| Traces | **Cloud Trace** — OpenTelemetry SDK in the app, generous free tier. |
| Errors | **Error Reporting** — auto-groups exceptions from logs, Slack notification channel. |
| Uptime | **Uptime Checks** on the public LB endpoint → alert policies wired to Slack + PagerDuty. |

## Cost estimate (monthly, low traffic)

| Item | Cost |
|---|---|
| Cloud Run (scale-to-zero, light traffic) | $5–20 |
| MongoDB Atlas M10 | ~$60 |
| Global HTTPS LB + Cloud Armor | ~$20 |
| Serverless VPC Access connector | ~$10 |
| Secret Manager + Logging + Monitoring | ~$5 |
| **Total** | **~$100–120** |

## Trade-offs & when to revisit

- **Cloud Run cold starts**: if p95 latency SLO is tight, set `min_instances=1` (adds ~$10–15/mo per service).
- **Atlas vs self-hosted**: once you have a dedicated SRE and 3+ services talking to Mongo, self-hosting on GKE with the MongoDB Operator becomes competitive.
- **GKE migration trigger**: move off Cloud Run when you need stateful workloads, sidecars (Istio, Envoy), cron jobs at scale, or per-pod GPU/TPU.
- **Multi-region**: the design is single-region. Add a second region with LB-level traffic steering and Atlas multi-region replica set when you have users outside the primary region.

## Security checklist

- [x] All traffic to Mongo over VPC peering, never public internet
- [x] TLS everywhere (LB managed cert, Atlas TLS, Secret Manager TLS)
- [x] Secrets in Secret Manager, not in env files or images
- [x] Per-service SA with least-privilege roles
- [x] WIF for CI — no long-lived SA keys in GitHub
- [x] Cloud Armor WAF + rate limit in front of public endpoint
- [x] Atlas DB user scoped to one database, `readWrite` only
- [x] Container images stored in private Artifact Registry
