# The AWS provider, region Mumbai. The cloudnet-tofu profile decides where its calls go:
# the free local cloud (setup/local-cloud.md) or, as an optional extra, a real account (setup/aws.md).
provider "aws" {
  region  = "ap-south-1"
  profile = "cloudnet-tofu"

  # Every resource that takes tags gets project = cloudnet, so one filter finds them all.
  default_tags {
    tags = {
      project = "cloudnet"
    }
  }
}
