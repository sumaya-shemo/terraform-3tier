terraform {
  backend "s3" {
    bucket       = "three-tier-tfstate-325422573322" # ← from bootstrap output
    key          = "three-tier/dev/terraform.tfstate"
    region       = "ap-southeast-2"
    encrypt      = true
    use_lockfile = true
  }
}