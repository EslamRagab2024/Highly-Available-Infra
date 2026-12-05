output "key_name" {
  value = aws_key_pair.this.key_name
}

output "private_key_path" {
  value = abspath(local_file.private_key.filename)
}

output "bastion_id" {
  value = aws_instance.bastion.id
}

output "bastion_public_ip" {
  value = aws_instance.bastion.public_ip
}

output "bastion_private_ip" {
  value = aws_instance.bastion.private_ip
}
