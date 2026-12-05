# Always get the latest Amazon Linux 2023 AMI (no hard-coded AMI ID)
# data "aws_ssm_parameter" "al2023" {
#   name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
# }

data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# Key pair: only the PUBLIC key is uploaded
resource "aws_key_pair" "this" {
  key_name   = "${var.name}-key"
  public_key = var.public_key
  tags       = var.tags
}
# ami=data.aws_ssm_parameter.al2023.value
# ---- Bastion ----
resource "aws_instance" "bastion" {
  ami                         = data.aws_ami.amazon_linux.id
  instance_type               = var.instance_type
  subnet_id                   = var.bastion_subnet_id
  vpc_security_group_ids      = [var.bastion_sg_id]
  key_name                    = aws_key_pair.this.key_name
  associate_public_ip_address = true
  metadata_options { http_tokens = "required" }
  tags = merge(var.tags, { Name = "${var.name}-bastion" })
}

# ---- IAM role so app servers can read the DB secret ----
resource "aws_iam_role" "app" {
  name = "${var.name}-app-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
  tags = var.tags
}

resource "aws_iam_role_policy" "read_db_secret" {
  name = "read-db-secret"
  role = aws_iam_role.app.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "secretsmanager:GetSecretValue"
      Resource = var.db_secret_arn
    }]
  })
}

resource "aws_iam_instance_profile" "app" {
  name = "${var.name}-app-profile"
  role = aws_iam_role.app.name
  tags = var.tags
}

# ---- App servers, spread across AZs with the modulo trick ----
resource "aws_instance" "app" {
  count                  = var.app_instance_count
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = var.instance_type
  subnet_id              = var.app_subnet_ids[count.index % length(var.app_subnet_ids)]
  vpc_security_group_ids = [var.app_sg_id]
  key_name               = aws_key_pair.this.key_name
  iam_instance_profile   = aws_iam_instance_profile.app.name
  metadata_options { http_tokens = "required" }

  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    db_host    = var.db_host
    secret_arn = var.db_secret_arn
    region     = var.region
  })
  user_data_replace_on_change = true

  tags = merge(var.tags, { Name = "${var.name}-app-${count.index + 1}" })
}