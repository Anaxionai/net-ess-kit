#!/bin/bash
# Run a command on one of CloudNet's local servers, or open a shell on it.
#
#   ./server.sh web                                        a shell on the server named web (leave it with: exit)
#   ./server.sh web curl -s -m 5 http://10.20.10.10:8080/  run one command on web
#   ./server.sh app-0 nft -f - < app-nftables.conf         send a file to a command on app-0
#
# On the local cloud each server is a Docker container named floci-aws-ec2-<instance id>.
# This script asks the local cloud for the instance ID behind the Name tag, then calls
# `docker exec`. It is the local cloud's stand-in for Session Manager: no SSH key, no open port.
# Keep this file with LF line endings.
set -euo pipefail
export MSYS_NO_PATHCONV=1   # Git Bash must not rewrite paths such as /var/log before Docker sees them

name="${1:?Give a server name, such as web, app-0 or app-1}"
shift

id=$(aws ec2 describe-instances --profile "${AWS_PROFILE:-cloudnet}" \
  --filters "Name=tag:Name,Values=$name" "Name=instance-state-name,Values=running" \
  --query "Reservations[].Instances[].InstanceId" --output text < /dev/null | tr -d '\r' | awk '{print $1}')

if [ -z "$id" ] || [ "$id" = "None" ]; then
  echo "No running server is named $name. List them: aws ec2 describe-instances --query \"Reservations[].Instances[].[Tags[0].Value,State.Name]\"" >&2
  exit 1
fi

container="floci-aws-ec2-$id"
if [ $# -eq 0 ]; then
  exec docker exec -it "$container" bash        # no command: an interactive shell
elif [ -t 0 ]; then
  exec docker exec "$container" "$@"            # a command, typed at the terminal
else
  exec docker exec -i "$container" "$@"         # a command that reads a file: ... < file
fi
