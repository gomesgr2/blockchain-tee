resource "aws_security_group" "sg_blockchain" {
  name        = "${var.prefix}-sg-blockchain"
  description = "Security group for blockchain"

  # SSH ingress - restrict with var.allowed_ssh_cidrs if provided
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = length(var.allowed_ssh_cidrs) > 0 ? var.allowed_ssh_cidrs : ["0.0.0.0/0"]
  }

  # Ganache RPC port - restrict to provided list (e.g., Azure VNet CIDRs) when available
  ingress {
    from_port   = 8545
    to_port     = 8545
    protocol    = "tcp"
    cidr_blocks = length(var.allow_8545_from) > 0 ? var.allow_8545_from : ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]  # Allow all outbound traffic
  }

  vpc_id = aws_vpc.vpc_blockchain.id
}
