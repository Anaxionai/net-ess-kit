# CloudNet: the P3 app, an OpenTofu skeleton and a free local cloud

CloudNet is the cloud network you build in P3 (weeks 6 and 7), as code. You build it on a **local cloud** on your laptop: free, with **no AWS account and no payment card**. The kit gives you three things to start from:

| Folder | What it is | Copy it to |
|---|---|---|
| `app/` | The tiny web app the servers run, and the two user-data scripts that start the servers | `cloudnet/app/` |
| `tofu-skeleton/` | OpenTofu files with the provider, the state location, an instance role, and the budget's JSON. **No network resources**: you write those | `cloudnet/infra/` |
| `local/` | The local cloud (`compose.yml`), a helper that opens a shell on a server (`server.sh`), and the rules file that filters packets on the app servers (`app-nftables.conf`) | `cloudnet/local/` |

Before you use them, do [`setup/local-cloud.md`](../../setup/local-cloud.md): the tools, the two profiles and the budget alarm.

**Want to build it on real AWS too?** [`AWS-OPTIONAL.md`](AWS-OPTIONAL.md) is an optional extra. AWS may ask for a payment card, and you never need it to pass.

## The design you build

```mermaid
flowchart LR
    user["Browser"] -->|"HTTPS 443"| edge["Public name<br/>HTTPS ends here"]
    edge --> web
    subgraph vpc["VPC 10.20.0.0/16"]
        subgraph pub["public subnets"]
            web["web<br/>Caddy, port 80"]
        end
        subgraph priv["private subnets, two zones"]
            alb["internal load balancer<br/>port 80"]
            app0["app-0<br/>port 8080"]
            app1["app-1<br/>port 8080"]
            ep["VPC endpoints<br/>S3, SSM"]
        end
    end
    web -->|"80"| alb
    alb -->|"8080, /healthz"| app0
    alb -->|"8080, /healthz"| app1
```

- Only `web` can be reached from outside. The load balancer is **internal** and the app servers have no public address.
- The public name is a free Cloudflare quick tunnel (task 18): HTTPS ends at Cloudflare, and the tunnel carries each request to Caddy on `web`. On a real server with its own name, Caddy would hold the certificate itself.
- The app servers reach AWS services through VPC endpoints. **There is no NAT gateway and no SSH.**
- Everything is built in steps across the P3 tasks; this picture is where you end up.

## `local/`: the local cloud

| File | What it is |
|---|---|
| `compose.yml` | Starts Floci, a free AWS emulator, on `http://localhost:4566`. `docker compose up -d` starts it, `docker compose down` stops it |
| `server.sh` | Runs a command on one of your servers, or opens a shell on it. It is the local stand-in for Session Manager: no SSH key and no open port |
| `app-nftables.conf` | The packet filter of an app server: your security group `app` and your network ACL, written as nftables rules |

### A shell on a server

On the local cloud each server is a Docker container named `floci-aws-ec2-<instance id>`. `server.sh` finds the instance ID behind a `Name` tag and calls `docker exec`. Run it from `cloudnet/infra/`:

```bash
../local/server.sh web                                          # a shell on web; leave it with: exit
../local/server.sh web curl -s -m 5 http://10.20.10.10:8080/    # one command on web
../local/server.sh app-0 tail -3 /var/log/cloudnet-app.log      # the app's log on app-0
```

`echo "exit $?"` after a command prints `curl`'s own exit code: `0` answered, `7` refused, `28` timed out.

### From your laptop to `web`

The local cloud publishes a port of a server on your laptop **only when a security group rule opens that port to `0.0.0.0/0`**. So your `web` group decides what the "internet" (your laptop) can reach:

```bash
docker ps --filter name=fwd
```

Each line is one published port. The name ends in the server's port (`-80`, `-443`), and `PORTS` shows the laptop's port, such as `0.0.0.0:30000->80/tcp`. Then `curl -s http://localhost:30000/` reaches Caddy on `web`. The laptop's port can change when `web` is replaced: look again after such an apply. `tofu output web_ip` prints `127.0.0.1`, because your laptop stands in for the public address.

(In a plain `docker ps`, every server's container also shows a laptop port from 2200 for port 22. Floci adds it by itself for SSH, whatever your rules say. You created no key pair, so nobody can sign in through it, and no task uses it. On AWS, your security groups would decide.)

### The rules file: you filter the packets

**The local cloud stores your security groups and your network ACL, but it does not filter packets with them.** `aws ec2 describe-security-group-rules` and `describe-network-acls` list what your code declared, yet every server can still reach every other one.

So you enforce the same rules yourself, inside each app server, with nftables (you met it in P1 and P2). `app-nftables.conf` has four chains:

| Chain | Stands for | Kind |
|---|---|---|
| `nacl_in`, `nacl_out` | The network ACL of the private subnets (`nacl.tf`) | **Stateless**: a reply needs its own rule in the other direction |
| `sg_in`, `sg_out` | The security group `app` (`security.tf`) | **Stateful**: `ct state established,related accept` lets replies pass |

A packet must pass the network ACL chain first and the security group chain second, as on AWS. Write one nftables line for each rule in your `.tf` files, and keep the two in step: when a task changes `security.tf` or `nacl.tf`, change this file too.

Load it on both app servers, from `cloudnet/infra/`, and again after every change:

```bash
../local/server.sh app-0 nft -f - < ../local/app-nftables.conf
../local/server.sh app-1 nft -f - < ../local/app-nftables.conf
../local/server.sh app-0 nft list table inet cloudnet       # what is loaded, with packet counters
```

How a rule in OpenTofu becomes a line in the file:

| In your `.tf` file | In `app-nftables.conf` |
|---|---|
| `app` ingress: TCP 8080 from the group `web` | `sg_in`: `ip saddr 10.20.0.10 tcp dport 8080 counter accept` (the web server's private address, here `10.20.0.10`) |
| `app` ingress: TCP 8080 from the group `alb` (task 17) | `sg_in`: the same line with the load balancer's address, `10.20.0.2` |
| Network ACL ingress 100: TCP 8080 from `10.20.0.0/23` | `nacl_in`: `ip saddr 10.20.0.0/23 tcp dport 8080 counter accept` |
| Network ACL egress 100: TCP 1024 to 65535 to `10.20.0.0/23` | `nacl_out`: `ip daddr 10.20.0.0/23 tcp dport 1024-65535 counter accept` |
| `app` egress: TCP 443 to a group or a prefix list (task 19) | `sg_out`: `ip daddr <range> tcp dport 443 counter accept` |

Three things to know:

- **A group becomes an address.** A security group rule can name another group. nftables cannot, so you write the private address of the server in that group. A replaced server gets a new address, so read the addresses again after an apply that replaces one: `aws ec2 describe-instances --query "Reservations[].Instances[].[Tags[?Key=='Name']|[0].Value,PrivateIpAddress,State.Name]" --output table`.
- **The load balancer has one address.** The local cloud's load balancer checks and forwards from the second address of your VPC range, `10.20.0.2`. The app's log shows it: `../local/server.sh app-0 tail -3 /var/log/cloudnet-app.log`.
- **New servers start with no rules.** Load the file again after every apply that makes new app servers.

The file as shipped keeps the network ACL chains open (`policy accept`). Task 10 closes them.

## What the local cloud does not do

| On AWS | On the local cloud | What you do |
|---|---|---|
| Security groups and network ACLs filter packets | Stored and listed only | The rules file |
| VPC endpoints carry traffic to S3 and Systems Manager | Stored and listed only: no traffic, no `pl-` route in the listing, no private DNS name | Declare and list them; explain the path of an update in `EGRESS.md` |
| `stop-instances` and `start-instances` bring a server back with the same private address and its programs running | A restarted server comes back with another address and no programs, so **do not stop a server here** | To take a server down, stop its app: `../local/server.sh app-0 sh -c 'kill $(cat /run/cloudnet-app.pid)'`. Start it again: `../local/server.sh app-0 bash /var/lib/user-data.sh` |
| OpenTofu removes the default allow-all egress rule of a new group | `describe-security-group-rules` still lists it | Nothing: your `.tf` files are what counts |
| Servers, addresses, the load balancer and endpoints bill by the hour | Nothing bills | Estimate the cost from AWS's public price pages (below) |
| Root user, MFA and a sign-in | None: one account, `000000000000` | Explain them in task 7's `## Why` |

## `app/`

| File | What it is |
|---|---|
| `app.py` | The app: Python's standard library only, port 8080. `/` answers with the server's hostname, private IP address and Availability Zone (read from the instance metadata service with IMDSv2). `/healthz` answers `200 ok` for the load balancer. `/json` gives the same facts as JSON |
| `app-init.sh` | User data for the app servers: it writes a copy of `app.py` to `/opt/cloudnet/app.py` and starts it. Use it with `user_data = file("../app/app-init.sh")` |
| `web-init.sh` | User data for the web server, a **template**: use it with `templatefile("../app/web-init.sh", { site = ..., upstream = ... })`. It runs Caddy 2 with the Caddyfile `<site> { reverse_proxy <upstream> }` |

Both scripts work on the local cloud and on real AWS. On AWS, systemd runs the app and Caddy runs in a Docker container. On the local cloud a server is a container with no systemd, so the scripts start the programs directly, and write their logs to `/var/log/cloudnet-app.log` and `/var/log/caddy.log`.

Try the app on your laptop first, in Git Bash:

```bash
cd cloudnet/app
python app.py      # or: uv run --python 3.12 python app.py
```

Open http://localhost:8080: the hostname is your laptop's, and the IP and zone say `unknown`, because there is no instance metadata service on a laptop. Stop it with Ctrl+C.

Rules for the two scripts:

- **LF line endings.** A script saved with CRLF fails on the server without a clear error. VS Code's status bar must say `LF`.
- **`templatefile()` and dollar signs.** In `web-init.sh`, `${site}` and `${upstream}` are template values. Any bash variable is written `$${name}`, so the template leaves it for bash. `app-init.sh` is read with `file()`, so it has no template values.
- **If you change `app.py`, copy the change into `app-init.sh` too.** The script carries its own copy.
- `user_data` runs once, when a server first starts, about two minutes after the apply. To run a changed script, the server must be replaced: `user_data_replace_on_change = true` does that on the next `tofu apply`.

## `tofu-skeleton/`

| File | What it is |
|---|---|
| `versions.tf` | OpenTofu 1.10 or newer, the AWS provider (the version in `VERSIONS.md`), and the **local state** at `../../../cloudnet.tfstate`: the module folder, shared by every task folder |
| `provider.tf` | Region `ap-south-1` (Mumbai), profile `cloudnet-tofu`, and the tag `project = cloudnet` on everything. The profile decides where the calls go: the local cloud, or a real account |
| `variables.tf` | `name` (the `Name` tag prefix) and `instance_type` (`t3.micro`). Your tasks add more |
| `outputs.tf` | Empty: your tasks add outputs |
| `iam.tf` | The role `cloudnet-ssm` and the instance profile `aws_iam_instance_profile.ssm` for every server. On AWS it lets Session Manager open a shell |
| `.gitignore` | `.terraform/`, `*.tfstate*`, `*.tfplan` |
| `budget.json`, `notifications-with-subscribers.json` | The budget `cloudnet-5usd` for `aws budgets create-budget` ([`setup/local-cloud.md`](../../setup/local-cloud.md)) |

First run, in Git Bash, in `cloudnet/infra/`:

```bash
export AWS_PROFILE=cloudnet
tofu init
tofu validate
tofu plan
```

`tofu plan` on the skeleton alone shows the three IAM resources to add. The budget is not in OpenTofu: you make it with the CLI.

## What it would cost on AWS

You buy nothing. In task 20 you estimate what the same network would cost on AWS, from its public price pages. These are the prices for Asia Pacific (Mumbai), on demand, read on 24 November 2026. Prices change: read the pages yourself and write your own date.

| Item | Price | When it bills |
|---|---|---|
| EC2 `t3.micro` | $0.0112 an hour each | while running |
| Public IPv4 address (the Elastic IP) | $0.005 an hour | while it exists, attached or not |
| Application Load Balancer | $0.0239 an hour, plus $0.008 per LCU-hour | while it exists |
| Interface VPC endpoint | $0.013 an hour per endpoint per zone | while it exists |
| S3 gateway endpoint | free | — |
| NAT gateway (**not used**) | $0.056 an hour, plus $0.056 per GB | — |

The price pages are https://aws.amazon.com/ec2/pricing/on-demand/, https://aws.amazon.com/vpc/pricing/, https://aws.amazon.com/elasticloadbalancing/pricing/ and https://aws.amazon.com/privatelink/pricing/. None of them asks you to sign in.

A full CloudNet build (web, two app servers, one Elastic IP, the load balancer, three interface endpoints in one zone) is about **$0.11 an hour**, so about $0.90 for an 8-hour day, and about **$80** if you forget it for a month. That is why a real cloud build ends with `tofu destroy` the same day, and why you practise it here.

## If something goes wrong

| What you see | What to do |
|---|---|
| `Could not connect to the endpoint URL` | The local cloud is not running: `docker compose up -d` in `cloudnet/local/`. |
| `tofu plan` wants to create everything again | The local cloud was restarted and forgot the network: that is right, apply. Or you are in the wrong folder: run `tofu` in `cloudnet/infra/` inside a task folder of this module. |
| `already exists` errors, or `docker compose down` says the network `is still in use` | See the table in [`setup/local-cloud.md`](../../setup/local-cloud.md). Never delete the state file while the local cloud holds a network. |
| The plan shows the `app` 8080 rule `updated in-place` again and again | The local cloud cannot change the source of an existing rule. Give the rule resource a new name (task 17 does), so OpenTofu deletes the old rule and creates a new one. |
| `cloudflared` prints `failed to dial` again and again | The network blocks the tunnel. Try `cloudflared tunnel --protocol http2 --url http://localhost:<port>`, or your phone's hotspot. Windows blocks the install? Run it in a container: `docker run --rm cloudflare/cloudflared:latest tunnel --no-autoupdate --url http://host.docker.internal:<port>` |
| A `floci` helper container is still listed after `tofu destroy` | Wait a minute: it stops by itself. `docker compose down` then leaves nothing. |
| `AssociateAddress ... InvalidParameterCombination` when `web` is replaced | The address is still tied to the old server for a moment. Run `tofu apply` again. |
| `curl` to the web server gives nothing or `502` | Wait 3 minutes after `apply`. Then read `../local/server.sh web tail -5 /var/log/caddy.log`, and check both scripts have LF endings. |
| `No running server is named ...` | `aws ec2 describe-instances` shows your servers and their states. After a restart of the local cloud, `tofu apply` first. |
| `nft: command not found` on a server | The server is still starting (wait 3 minutes), or it could not download: run `../local/server.sh app-0 dnf install -y nftables`, before your rules are loaded. |
| A blocked test answers | The rules are not loaded on that server: new and restarted servers have none. Load the file again. |
| Every test times out after you loaded the rules | Read `../local/server.sh app-0 nft list table inet cloudnet`: is the address in `sg_in` the caller's private address? Did you close a network ACL chain with no rule in it? |
| A target stays `unhealthy` | Is the app running (`../local/server.sh app-0 curl -s localhost:8080/healthz`)? Does `sg_in` allow the load balancer's address, `10.20.0.2`? If you ran `stop-instances`, replace that server: `tofu apply -replace='aws_instance.app[0]'`, then load the rules. |
| After you start an app again, its page says `private ip: unknown` | Your rules also stop the app from asking the metadata service for its address. That is expected; the hostname still tells the two servers apart. |
| `Invalid template interpolation value` or `vars map does not contain key` | A bash variable in `web-init.sh` is written `${name}`. Write it `$${name}`. |
| `the input device is not a TTY` | Use the Git Bash terminal inside VS Code, or put `winpty` in front of `../local/server.sh web`. |
