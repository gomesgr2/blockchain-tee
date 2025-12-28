output "ganache_public_ip" {
  value = aws_instance.ec2_instance_blockchain.public_ip
}

output "task_manager_private_ips" {
  value = azurerm_network_interface.task_manager_ni[*].private_ip_address
}

output "tee_public_ips" {
  # collect public_ip_sgx from each module instance (may be null)
  value = module.vm_instance[*].public_ip_sgx
}
