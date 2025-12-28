resource "aws_key_pair" "ssh_key" {
  key_name   = "pgc-key"
  public_key = var.public_key_ssh
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-focal-20.04-amd64-server-*"]
  }
}

resource "aws_instance" "ec2_instance_blockchain" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = "t3.micro"  # AWS Free Tier eligible instance type
  key_name      = aws_key_pair.ssh_key.key_name

  subnet_id = aws_subnet.subnet_blockchain.id
  vpc_security_group_ids = [aws_security_group.sg_blockchain.id]

  associate_public_ip_address = true

  user_data = <<-USERDATA
              #!/bin/bash
              set -e
              if ! command -v docker >/dev/null 2>&1; then
                apt-get update
                apt-get install -y docker.io
              fi
              docker pull ${var.dockerhub_image_blockchain}
              if [ $(docker ps -a --format '{{.Names}}' | grep -c '^ganache$') -eq 0 ]; then
                docker run --name ganache -d -p 8545:8545 ${var.dockerhub_image_blockchain}
              else
                docker restart ganache || docker start ganache
              fi
              USERDATA

  tags = {
    Name = "${var.prefix}-ec2-blockchain"
  Role = "ganache-consensus"
  }
}