# Optional: CloudNet on a real AWS account

> **You never need this page to pass.** P3's path is free: the local cloud on your laptop ([`README.md`](README.md) and [`setup/local-cloud.md`](../../setup/local-cloud.md)). This extra earns no extra marks. **AWS may ask for a payment card** when you sign up. No card, or the card is refused? Use the free path, and do not borrow a card.

The same OpenTofu code builds CloudNet on a real AWS account in Mumbai (`ap-south-1`). Real security groups and network ACLs filter the packets, the endpoints carry real traffic, and the site gets its own name with a Let's Encrypt certificate. It also bills by the hour, so you set a budget alarm first and run `tofu destroy` at the end of every working day. Tell your mentor before you start.

The marking rules of every P3 task accept this path in place of the local cloud. Use one path for the whole of P3: the state file holds one network.

**Facts checked on 24 November 2026** on aws.amazon.com and in AWS's documentation.

## What changes, task by task

Do the task's brief, with these differences. Where the brief says `../local/server.sh <name>`, open a shell with **Session Manager** instead: EC2 console, select the server, **Connect**, **Session Manager**, **Connect**. It needs no SSH key and no open port. You need no rules file: AWS enforces your security groups and your network ACL.

| Task | On AWS |
|---|---|
| 7 | Do [`setup/aws.md`](../../setup/aws.md) in place of `setup/local-cloud.md`: the Free plan account, MFA on the root user, no root keys, an IAM user, `aws login`, the `cloudnet-tofu` profile and the budget. Paste `get-caller-identity` for both profiles (an ARN with `:user/`, not `root`), the `AccountMFAEnabled` 1 and `AccountAccessKeysPresent` 0 lines of `get-account-summary`, and `describe-budgets` |
| 8 | No difference. `ExpiredToken`? Run `aws login --profile cloudnet` again |
| 9 | `curl -s http://$(tofu output -raw web_ip)/` reaches the web server on its Elastic IP. Servers bill by the hour: `tofu apply` when you start, `tofu destroy` when you stop for the day. `VcpuLimitExceeded` on a new account? Tell your mentor, and use `count = 1` for the app servers until the limit rises |
| 10 | From Git Bash, test `http://<web_ip>/`, then `:8080` and `:22`: the last two time out (exit 28). From a Session Manager shell on `web`, test both app servers on 8080, then port 22. The stateless test needs only `nacl.tf`: comment out the `egress` block, apply, and the `curl` times out |
| 17 | Do tasks 17 to 20 on one day: the load balancer bills by the hour. Take a server down with `aws ec2 stop-instances --instance-ids <id>`, and bring it back with `start-instances`. The load balancer's name gives private addresses only: `dig +short <alb_dns_name>` |
| 18 | In place of the tunnel: point a DuckDNS name at the web server and let Caddy get the certificate. See "Task 18 on AWS" below |
| 19 | In a Session Manager shell on `app-0`: `getent hosts ssm.ap-south-1.amazonaws.com` gives a `10.20.` address, `sudo dnf check-update --releasever=latest` and `sudo dnf upgrade -y --releasever=latest` work through the S3 endpoint, and `curl -s -m 5 https://github.com` times out. The private route table shows a `pl-` route. Paste them in place of the rules-file steps |
| 20 | `cost.md` is a record, not an estimate: the hours each part ran, and the budget's actual spend the next day. See "Task 20 on AWS" below |
| 21 | Your README's build commands are `aws login`, `tofu init`, `tofu apply` and the DuckDNS update |

## Task 18 on AWS: a DuckDNS name and Let's Encrypt

1. On https://www.duckdns.org, sign in and add a subdomain, such as `cloudnet-asha`. Set its **current ip** to the web server's address (`tofu output -raw web_ip`). The page shows your **token**: it works like a password, so keep it out of every file.
2. In the Ubuntu (WSL) terminal, run `dig +noall +answer <name>.duckdns.org` until it shows that address. Paste it, with its TTL, under `## DNS`.
3. In `variables.tf`, set `site_name`'s default to `"<name>.duckdns.org"`. Run `tofu plan -out cloudnet.tfplan`: only `web` is replaced. Apply. The Elastic IP moves to the new server, so DNS stays right, and Caddy asks Let's Encrypt for a certificate.
4. Wait 2 minutes. Run `curl -iL <name>.duckdns.org/healthz`: a `308` redirect, then `200` over HTTPS. In WSL, `curl -svL <name>.duckdns.org/ -o /dev/null 2>&1 | grep -E "subject:|issuer:|expire date"` shows Let's Encrypt as the issuer. Paste both under `## HTTPS`.
5. Run `for i in 1 2 3 4; do curl -sL <name>.duckdns.org/; echo; done`: both app servers answer over HTTPS.
6. Check for back doors: `curl -s -m 5 http://<web_ip>:8080/; echo "exit $?"` times out, and `dig +short <alb_dns_name>` gives private addresses only.
7. In `HTTPS.md`, HTTPS ends on Caddy. Explain why the load balancer cannot hold the certificate: DuckDNS has no CNAME records, and ACM checks a name with one.

No certificate? In Session Manager on `web`, run `sudo docker logs caddy`. Let's Encrypt gives one name only 5 certificates in 7 days, and each new `web` asks for one: change the web server's user data at most twice more that week, or use a second DuckDNS name. Never delete Caddy's `/data` volume to "retry".

## Task 20 on AWS: the cost record and the teardown

1. `cost.md`: the hourly price of each billing part (3 servers, 1 public IPv4 address, the load balancer, 3 interface endpoints), the hours each ran, the total and a 30-day month.
2. Clear the DNS record: `curl "https://www.duckdns.org/update?domains=<name>&token=<token>&clear=true"` prints `OK`. Paste only `OK` under `## Teardown`, never the token.
3. `tofu destroy`, `tofu state list` and the proof listings are the same as in the brief. `tofu destroy` stops with a dependency error? Run it again: the network interfaces of the load balancer and the endpoints can take a few minutes to go.
4. The next day, run `aws budgets describe-budget --account-id <id> --budget-name cloudnet-5usd`. Paste `CalculatedSpend` under `## Actual spend`, with the time you read it, and compare it with your estimate and with Cost Explorer's figure in `cost.md`. It can show `0.0` for up to a day, because budgets update up to three times a day.
5. Keep the budget: it costs nothing, and it is not in OpenTofu's state.

## What it costs

The prices are in [`README.md`](README.md): about $0.11 an hour for the full build, about $0.90 for an 8-hour day, and about $80 if you forget it for a month. On the Free plan, credits pay for it, but they run out.

**The rule: `tofu destroy` at the end of every working day, `tofu apply` the next morning.** The budget stays.

## If something goes wrong on AWS

| What you see | What to do |
|---|---|
| `NoCredentialProviders`, `ExpiredToken` or `failed to refresh cached credentials` | Your sign-in expired (up to 12 hours). `aws login --profile cloudnet`, then repeat the `tofu` command. |
| `curl` to the web server gives nothing or `502` | Wait 3 minutes after `apply`: the web server installs Docker first. Then check the `app` group's 8080 rule, and that both scripts have LF endings. |
| A server is missing from Session Manager | It needs the instance profile, and (in a private subnet) the SSM endpoints of task 19. Reboot it after the endpoints exist. |
| `dnf` hangs on an app server | Check the network ACL rules 120 and 130 and the `pl-` route. S3 traffic needs both. |
| Targets stay `unhealthy` | Check the network ACL rules 110 and 120 for the load balancer, and the `app` rule's source group. |
| You switched from the local cloud to AWS | The two cannot share a state file. Run `tofu destroy` on the local cloud first, then change the profiles as in `setup/aws.md`. |
