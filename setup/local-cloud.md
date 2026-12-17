# Set up the local cloud (P3, free)

P3 CloudNet builds a cloud network with OpenTofu: a VPC, subnets, route tables, security groups, a network ACL, servers, a load balancer and VPC endpoints. You build it on a **local cloud** on your own laptop. It costs nothing: **no AWS account, no sign-up and no payment card**.

The local cloud is **Floci**, a free, open-source AWS emulator that runs in Docker. It answers the same API calls as AWS, so the `aws` commands and the OpenTofu code are the same as on a real account. Each server runs as a container on your laptop.

Do Parts 1 to 5 in P3 task 7, in order. Part 6 is the rule for every day after that. Run `aws`, `tofu` and `docker` in **Git Bash**.

**Want to try a real AWS account too?** [`aws.md`](aws.md) is an optional extra. AWS may ask for a payment card, and you never need it to pass.

**Facts checked on 17 December 2026**, by building all of CloudNet on Floci 2.5.0 with the versions in [`VERSIONS.md`](../VERSIONS.md). Floci's own pages say it needs no account and no auth token ([floci.io](https://floci.io)).

## What is real here, and what is not

| On the local cloud | What it means for you |
|---|---|
| The API is real enough for OpenTofu: `tofu plan`, `apply` and `destroy`, and every `aws ... describe-...` listing | Your `.tf` files and your listings are the same as on AWS |
| Each server is a container with its private address from your subnet. The app, Caddy and the load balancer's health checks really run | `curl` tests give real answers |
| Security groups and network ACLs are **stored, not enforced** | You filter the packets yourself with one rules file, `cloudnet/local/app-nftables.conf` ([`labs/cloudnet/README.md`](../labs/cloudnet/README.md)) |
| VPC endpoints are **stored**, and send no traffic | You declare and list them, and explain the path of an update in writing |
| Nothing bills, and there is no sign-in | You still set a budget and write a cost estimate, because a real cloud bills by the hour |
| The account is `000000000000`, and the keys are the fake pair `test` / `test` | They are not secrets. They open nothing outside your laptop |

## Part 1: the tools

You have Docker Desktop since week 1. Install two more:

- **AWS CLI v2**: `winget install --exact --id Amazon.AWSCLI`. Close every Git Bash window and open a new one, then check `aws --version`.
- **OpenTofu**: `winget install --exact --id=OpenTofu.Tofu --version <version>`, with the version in `VERSIONS.md`. Open a new Git Bash and check `tofu version`.

Both are free programs. Neither one asks you to sign in.

## Part 2: start the local cloud

Copy the kit's folders into your task folder first (task 7, step 1). Then, in `cloudnet/local/`:

```bash
docker compose up -d
docker compose ps
```

`ps` shows the service `floci` as `Up` and `(healthy)`, on `127.0.0.1:4566`: only your own laptop can reach it. The first start downloads the image (about 400 MB).

Read [`compose.yml`](../labs/cloudnet/local/compose.yml): it is short, and every line has a comment.

## Part 3: two CLI profiles

A **profile** tells the CLI where to send its calls and which keys to use. Open the config file in VS Code:

```bash
mkdir -p ~/.aws
code ~/.aws/config
```

Add these two profiles, and save:

```ini
[profile cloudnet]
region = ap-south-1
output = json
endpoint_url = http://localhost:4566
aws_access_key_id = test
aws_secret_access_key = test

[profile cloudnet-tofu]
region = ap-south-1
endpoint_url = http://localhost:4566
aws_access_key_id = test
aws_secret_access_key = test
```

- `endpoint_url` sends every call to the local cloud, not to AWS.
- `test` / `test` is a fake key pair. A real access key must never be written in a file like this: on a real account you sign in with `aws login`, which keeps no key on your laptop ([`aws.md`](aws.md)).
- The kit's `provider.tf` uses the profile `cloudnet-tofu`, so OpenTofu talks to the local cloud too. You change no `.tf` file for it.

Check both profiles:

```bash
export AWS_PROFILE=cloudnet
aws sts get-caller-identity
aws sts get-caller-identity --profile cloudnet-tofu
```

Each prints the account `000000000000`. Run `export AWS_PROFILE=cloudnet` in every new Git Bash window.

### One download of the AWS provider

Every P3 task folder runs `tofu init`, and each init would download the AWS provider again (hundreds of MB). A plugin cache keeps one copy. In Git Bash, once:

```bash
echo 'export TF_PLUGIN_CACHE_DIR="$HOME/.terraform.d/plugin-cache"' >> ~/.bashrc
mkdir -p ~/.terraform.d/plugin-cache
source ~/.bashrc
echo "$TF_PLUGIN_CACHE_DIR"
```

## Part 4: an admin group and user

On a real account you never work as the root user. You make a group with the rights, and a user in that group. Practise it here with the CLI. Put your own first name in place of `asha`:

```bash
aws iam create-group --group-name admins
aws iam attach-group-policy --group-name admins --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
aws iam create-user --user-name asha-admin
aws iam add-user-to-group --group-name admins --user-name asha-admin
```

Create **no access keys** for the user. Then paste these three outputs into your evidence:

```bash
aws iam get-group --group-name admins
aws iam list-access-keys --user-name asha-admin
aws iam get-account-summary
```

They show your user in the group `admins`, an empty key list, and `Users` 1, `Groups` 1 and `AccountAccessKeysPresent` 0.

The local cloud has no sign-in, so there is no password and no MFA here: `AccountMFAEnabled` stays 0, and `get-caller-identity` says `root`. On a real account both must be different, and your `## Why` section says why.

## Part 5: the budget alarm, before anything else

A budget compares your spending with an amount you choose, and emails you when it passes a threshold. On a real account you create it **before** you build anything. Do the same here: the commands are the same.

**Budgets alert. They never stop spending.** A budget only sends an email, and its numbers can be hours late. The only way to stop spending is to destroy what you built.

The two files are in your `cloudnet/infra/` folder:

| File | What it says |
|---|---|
| `budget.json` | Budget `cloudnet-5usd`: a `COST` budget of 5 USD, `MONTHLY`, counting usage before credits (`IncludeCredit` false) |
| `notifications-with-subscribers.json` | Two email alerts: **80% of 5 USD, actual** spend, and **100%, forecasted** spend |

In Git Bash, in `cloudnet/infra/`:

```bash
aws budgets create-budget --account-id 000000000000 \
  --budget file://budget.json \
  --notifications-with-subscribers file://notifications-with-subscribers.json
aws budgets describe-budgets --account-id 000000000000
aws budgets describe-notifications-for-budget --account-id 000000000000 --budget-name cloudnet-5usd
```

`create-budget` prints nothing when it works. The other two show `cloudnet-5usd`, `5` USD, `MONTHLY`, and the two alerts: `ACTUAL` at 80 and `FORECASTED` at 100. The local cloud sends no email and counts no spending, so you may leave the example address in the file.

## Part 6: the daily rule

1. **When you start work:** open Docker Desktop, then in `cloudnet/local/` run `docker compose up -d`. In `cloudnet/infra/` run `export AWS_PROFILE=cloudnet` and `tofu apply`. Your code builds the whole network again in a few minutes.
2. **Wait about 3 minutes** after an apply that makes servers: each server installs its programs first.
3. **Load your rules file again** after every apply that makes new app servers (from task 10 on): new servers start with no rules.
4. **When you stop for the day:** in `cloudnet/infra/` run `tofu destroy`, then in `cloudnet/local/` run `docker compose down`. On a real cloud this habit is what keeps the bill small.

**The local cloud forgets everything when it stops**: the network, the servers, the budget and the admin user. Your `.tf` files are the network; `tofu apply` brings it back.

**Always `tofu destroy` first, then `docker compose down`.** If the local cloud stops while servers exist (a laptop restart, or `down` too early), their containers stay behind. Start the local cloud again: it removes them, and `tofu plan` then shows everything to add again. That is right: apply. Never delete the state file to "fix" this.

## Secrets: what never goes into Git

- any real password, access key or MFA code (on the free path you have none);
- `*.tfstate` and `*.tfplan` files (the kit's `.gitignore` lists them).

The account `000000000000`, the keys `test` and the addresses of your local servers are not secrets.

## If something goes wrong

| What you see | What to do |
|---|---|
| `tofu plan` wants to add everything again | The local cloud was restarted and forgot the network. That is right: run `tofu apply`, wait 3 minutes, and load your rules file again. |
| `already exists` errors from `tofu apply` | The state file was deleted or belongs to another folder while the local cloud still holds the network. Run `tofu` in `cloudnet/infra/` of a task folder of this module. If the state is lost: `docker compose down`, `docker compose up -d`, then `tofu apply`. |
| `docker compose down` says the network `is still in use` | Servers were still running. Run `docker compose up -d` (it removes them), then `docker compose down` again. Next time, `tofu destroy` first. |
| `Could not connect to the endpoint URL: "http://localhost:4566/"` | The local cloud is not running. Open Docker Desktop, then `docker compose up -d` in `cloudnet/local/`. |
| `The config profile (cloudnet) could not be found` | Part 3: the two profiles go in `~/.aws/config`, each with the word `profile` in its heading. |
| `aws: command not found` or `tofu: command not found` | Close every Git Bash window and open a new one. |
| `Unable to locate credentials` | A profile has no `aws_access_key_id` line, or you forgot `export AWS_PROFILE=cloudnet`. |
| `port is already allocated` for 4566 | Another program uses the port. Stop the other local cloud: `docker ps`, then `docker compose down` in its folder. |
| `DuplicateRecordException` from `create-budget` | The budget exists already. `describe-budgets` shows it. |
| `the input device is not a TTY` | Use the Git Bash terminal inside VS Code, or put `winpty` in front of the command. |
