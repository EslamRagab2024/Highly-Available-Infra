resource "aws_security_group" "nat" {
  name        = "${var.name_prefix}-nat-sg"
  description = "NAT instance: accept traffic from inside the VPC only"
  vpc_id      = var.vpc_id

  tags = { Name = "${var.name_prefix}-nat-sg" }
}

resource "aws_vpc_security_group_ingress_rule" "from_vpc" {
  security_group_id = aws_security_group.nat.id
  description       = "All traffic from the VPC"
  cidr_ipv4         = var.vpc_cidr
  ip_protocol       = "-1"
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.nat.id
  description       = "Internet access"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_instance" "this" {
  ami                         = var.ami_id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [aws_security_group.nat.id]
  associate_public_ip_address = true
  source_dest_check           = false # required so the instance can forward traffic
  user_data_replace_on_change = true  # a changed script must recreate the NAT, otherwise it never runs

  metadata_options {
    http_tokens = "required"
  }

  # The interface name differs between instance types (eth0 / ens5), so detect it.
  user_data = <<-EOF
    #!/bin/bash
    set -eux

    # Small instance: add swap so nothing is killed for lack of memory.
    fallocate -l 1G /swapfile
    chmod 600 /swapfile
    mkswap /swapfile
    swapon /swapfile
    echo '/swapfile none swap sw 0 0' >> /etc/fstab

    # Forward packets between the private subnets and the internet.
    echo "net.ipv4.ip_forward = 1" > /etc/sysctl.d/90-nat.conf
    sysctl --system

    # Source NAT with nftables (already in RHEL 9, nothing to install).
    # The interface name differs between instance types (eth0 / ens5), so detect it.
    IFACE=$(ip -o -4 route show to default | awk '{print $5}' | head -n1)
    nft add table ip nat
    nft add chain ip nat postrouting '{ type nat hook postrouting priority 100 ; }'
    nft add rule ip nat postrouting oifname "$IFACE" masquerade

    # Keep the rules after a reboot.
    nft list ruleset > /etc/sysconfig/nftables.conf
    systemctl enable nftables
  EOF

  tags = { Name = "${var.name_prefix}-nat-instance" }
}
