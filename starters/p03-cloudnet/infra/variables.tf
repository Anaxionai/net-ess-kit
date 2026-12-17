# Values you may change in one place. Your tasks add more (for example site_name).

variable "name" {
  description = "Prefix for Name tags"
  type        = string
  default     = "cloudnet"
}

variable "instance_type" {
  description = "EC2 type for the servers: t3.micro is on the AWS Free plan's list"
  type        = string
  default     = "t3.micro"
}

# TODO(task 18): variable "site_name" for the web server's site: ":80" behind the tunnel
#                (on the optional AWS path, your DuckDNS name).
