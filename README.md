# GCP Infrastructure Proposal

Infrastructure design for running a Node.js/MongoDB service on GCP with auto-scaling, secure access, and startup-friendly cost.

## Contents

- [`docs/architecture.md`](docs/architecture.md) — written explanation + architecture diagram
- [`terraform/`](terraform/) — minimal Terraform skeleton implementing the design

## TL;DR

| Concern | Choice |
|---|---|
| Compute | Cloud Run (scale-to-zero, managed) |
| Database | MongoDB Atlas M10, VPC-peered |
| Ingress | Global HTTPS LB + Cloud Armor + Cloud CDN |
| Networking | VPC + Serverless VPC Access connector |
| Secrets | Secret Manager, mounted into Cloud Run |
| IAM | Per-service SA, least privilege; WIF for CI |
| Observability | Cloud Logging / Monitoring / Trace / Error Reporting |
| Est. cost | ~$100–120/mo at low traffic |

## Apply

```bash
cd terraform
terraform init
terraform plan -var="project_id=YOUR_PROJECT" -var="mongo_uri=mongodb+srv://..."
terraform apply
```
