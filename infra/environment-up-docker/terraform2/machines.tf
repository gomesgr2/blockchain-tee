locals {
    machine_locations = length(var.location_list) > 0 ? var.location_list : [for i in range(var.number_machines) : var.location]
}

module "vm_instance" {
        source                        = "./tee_machine"
        count                         = var.number_machines
        # resource group and subnet are selected based on the machine's desired location
        resource_group_name           = azurerm_resource_group.rg_each[local.machine_locations[count.index]].name
        account_index = count.index
        subnet_id                     = azurerm_subnet.subnet_each[local.machine_locations[count.index]].id
        public_key_ssh                = var.public_key_ssh
        public_ip_blockchain          = "http://${aws_instance.ec2_instance_blockchain.public_ip}:8545"
        dockerhub_image_sgx_untrusted = var.dockerhub_image_sgx_untrusted
        dockerhub_image_sgx           = var.dockerhub_image_sgx
        dockerhub_image_nginx         = var.dockerhub_image_nginx
        location                      = local.machine_locations[count.index]
        prefix                        = var.prefix
        manifest_path                 = var.manifest_path
        enclave_key_path              = var.enclave_key_path
    generate_public_ip            = length(var.generate_public_ip) > 0 ? var.generate_public_ip : var.generate_public_ip_defaults
        number_untrusted_containers   = var.number_untrusted_containers
}


###########################################
# Task Manager VMs (Azure) - simple model
###########################################

resource "azurerm_linux_virtual_machine" "task_manager" {
  count               = var.task_manager_count
  name                = "${var.prefix}-tm-${count.index}"
  location            = length(var.task_manager_location_list) > 0 ? var.task_manager_location_list[count.index] : var.location
  resource_group_name = length(var.task_manager_location_list) > 0 ? azurerm_resource_group.rg_each[var.task_manager_location_list[count.index]].name : azurerm_resource_group.rg_each[var.location].name
  size                = var.task_manager_size

  admin_username = "ubuntu"

  os_disk {
    name                 = "${var.prefix}-tm-osdisk-${count.index}"
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-focal"
    sku       = "20_04-lts-gen2"
    version   = "latest"
  }

  custom_data = base64encode(<<-CUSTOM
    #!/bin/bash
    apt-get update
    apt-get install -y docker.io
    # pull task-manager image (assumes image exists in registry)
    docker pull ${var.dockerhub_image_sgx_untrusted}
    # user should replace with task-manager image
    CUSTOM
  )

  admin_ssh_key {
    username   = "ubuntu"
    public_key = var.public_key_ssh
  }
  network_interface_ids = [azurerm_network_interface.task_manager_ni[count.index].id]
}

resource "azurerm_network_interface" "task_manager_ni" {
  count               = var.task_manager_count
  name                = "${var.prefix}-tm-ni-${count.index}"
  location            = length(var.task_manager_location_list) > 0 ? var.task_manager_location_list[count.index] : var.location
  resource_group_name = azurerm_resource_group.rg_each[length(var.task_manager_location_list) > 0 ? var.task_manager_location_list[count.index] : var.location].name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.subnet_each[length(var.task_manager_location_list) > 0 ? var.task_manager_location_list[count.index] : var.location].id
    private_ip_address_allocation = "Dynamic"
  }
}
