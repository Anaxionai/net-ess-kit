# Starter: CloudNet (P3, Guided)

This folder becomes your `cloudnet/` folder in P3 task 7. It holds the kit's app, OpenTofu skeleton and local cloud in place (`app/`, `infra/` and `local/`), plus **the VPC of task 8 done** in `infra/vpc.tf`, and one file per later task with `TODO(task N)` comments where your resources go.

## Copy it in

In **Git Bash**, in P3 task 7's folder, copy the starter and start the local cloud. Then do [`setup/local-cloud.md`](../../setup/local-cloud.md): the two profiles, the admin user and the budget.

```bash
cp -r ~/net-ess-kit/starters/p03-cloudnet cloudnet
cd cloudnet/local
docker compose up -d
cd ../infra
export AWS_PROFILE=cloudnet
tofu init
tofu validate
```

`tofu validate` says `Success! The configuration is valid.` As shipped, `tofu plan` adds the IAM role and instance profile from `iam.tf` and the VPC. Everything runs on your laptop, free: no AWS account and no payment card.

## What is included

| Path | What it is |
|---|---|
| `app/` | The kit's app and user-data scripts, unchanged (see the kit's `labs/cloudnet/README.md`) |
| `infra/versions.tf`, `provider.tf`, `iam.tf`, `.gitignore`, the budget JSON files | The kit's skeleton, unchanged |
| `infra/variables.tf`, `infra/outputs.tf` | The skeleton's files with TODOs for the variables and outputs your tasks add |
| `infra/vpc.tf` | **The VPC, done**; the subnets, gateway and route tables are TODO |
| `infra/security.tf`, `servers.tf`, `nacl.tf`, `lb.tf`, `endpoints.tf` | Comments only, one per resource your tasks add |
| `local/compose.yml`, `local/server.sh` | The kit's local cloud and its shell helper, unchanged (see the kit's `labs/cloudnet/README.md`) |
| `local/app-nftables.conf` | The rules file of the app servers, with `TODO(task N)` comments where your rules go |
| `ACCESS.md` | The traffic matrix's columns |

## Every TODO

| Task | Files |
|---|---|
| 8 | `infra/vpc.tf`, `infra/outputs.tf` |
| 9 | `infra/security.tf`, `infra/servers.tf`, `infra/outputs.tf`, `ACCESS.md` |
| 10 | `infra/nacl.tf`, `local/app-nftables.conf` |
| 17 | `infra/lb.tf`, `infra/security.tf`, `infra/nacl.tf`, `infra/servers.tf`, `infra/outputs.tf`, `local/app-nftables.conf` |
| 18 | `infra/variables.tf`, `infra/servers.tf` |
| 19 | `infra/endpoints.tf`, `infra/security.tf`, `infra/nacl.tf`, `local/app-nftables.conf` |
| 20 | No starter file: the teardown uses your code as it stands |

Find what is left with `grep -rn "TODO(task" cloudnet/`.

## What you still write yourself

Every resource except the VPC and the IAM role, every security-group and ACL rule from your own matrix (in OpenTofu and in the rules file), the outputs, `evidence.md`, `ACCESS.md`'s rows, `HTTPS.md`, `EGRESS.md` and `AI_LOG.md`.

**Every working day ends with `tofu destroy`, then `docker compose down`.**

A real AWS account is an optional extra: see the kit's `labs/cloudnet/AWS-OPTIONAL.md`.
