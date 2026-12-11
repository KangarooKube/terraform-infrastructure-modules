output "resource_group_name" {
  description = "Resource group containing all runner infrastructure"
  value       = azurerm_resource_group.rg.name
}

output "resource_group_id" {
  description = "Resource group ID"
  value       = azurerm_resource_group.rg.id
}

output "location" {
  description = "Azure region"
  value       = azurerm_resource_group.rg.location
}

output "vnet_name" {
  description = "Virtual network name"
  value       = azurerm_virtual_network.vnet.name
}

output "vnet_id" {
  description = "Virtual network ID"
  value       = azurerm_virtual_network.vnet.id
}

output "vnet_address_space" {
  description = "Virtual network address space"
  value       = azurerm_virtual_network.vnet.address_space
}

output "runners_subnet_id" {
  description = "ID of the subnet hosting the Linux runner VMSS"
  value       = azurerm_subnet.runners.id
}

output "runners_subnet_name" {
  description = "Name of the subnet hosting the Linux runner VMSS"
  value       = azurerm_subnet.runners.name
}

output "bastion_subnet_id" {
  description = "AzureBastionSubnet ID"
  value       = azurerm_subnet.bastion.id
}

output "bastion_subnet_address_prefix" {
  description = "AzureBastionSubnet address prefix (source for SSH/RDP allow rules)"
  value       = local.bastion_subnet_prefix
}

output "nsg_id" {
  description = "ID of the NSG attached to the Linux runners subnet"
  value       = azurerm_network_security_group.runners.id
}

output "nsg_name" {
  description = "Name of the NSG attached to the Linux runners subnet"
  value       = azurerm_network_security_group.runners.name
}

output "bastion_public_ip_id" {
  description = "Bastion public IP resource ID"
  value       = azurerm_public_ip.bastion.id
}

output "bastion_public_ip_address" {
  description = "Bastion public IP address"
  value       = azurerm_public_ip.bastion.ip_address
}

output "network" {
  description = "Shared network handle for attaching another runner pool (e.g. modules/github-runner/azure-vmss-windows `network` input) to this resource group, VNet and Bastion."
  value = {
    resource_group_name           = azurerm_resource_group.rg.name
    location                      = azurerm_resource_group.rg.location
    virtual_network_name          = azurerm_virtual_network.vnet.name
    bastion_subnet_address_prefix = local.bastion_subnet_prefix
    bastion_name                  = azurerm_bastion_host.this.name
  }
  depends_on = [azurerm_subnet_network_security_group_association.runners]
}

output "vmss_name" {
  description = "VMSS name (used as --target-resource-id base for SSH via Bastion)"
  value       = azurerm_linux_virtual_machine_scale_set.this.name
}

output "vmss_resource_id" {
  description = "VMSS resource ID"
  value       = azurerm_linux_virtual_machine_scale_set.this.id
}

output "bastion_name" {
  description = "Azure Bastion host name"
  value       = azurerm_bastion_host.this.name
}

output "bastion_resource_id" {
  description = "Azure Bastion resource ID"
  value       = azurerm_bastion_host.this.id
}

output "admin_username" {
  description = "Admin username on the VMSS instances"
  value       = var.admin_username
}

output "ssh_via_bastion_hint" {
  description = "Sample command to SSH into the first VMSS instance via Bastion. Replace 0 with the instance index from `az vmss list-instances`."
  value = format(
    "INSTANCE_ID=$(az vmss list-instances -g %s -n %s --query '[0].id' -o tsv) && az network bastion ssh --resource-group %s --name %s --target-resource-id \"$INSTANCE_ID\" --auth-type ssh-key --username %s --ssh-key ~/.ssh/id_ed25519",
    azurerm_resource_group.rg.name,
    azurerm_linux_virtual_machine_scale_set.this.name,
    azurerm_resource_group.rg.name,
    azurerm_bastion_host.this.name,
    var.admin_username,
  )
}

output "tunnel_via_bastion_hint" {
  description = "Sample command to open a local tunnel to the first VMSS instance via Bastion."
  value = format(
    "INSTANCE_ID=$(az vmss list-instances -g %s -n %s --query '[0].id' -o tsv) && az network bastion tunnel --resource-group %s --name %s --target-resource-id \"$INSTANCE_ID\" --resource-port 22 --port 50022",
    azurerm_resource_group.rg.name,
    azurerm_linux_virtual_machine_scale_set.this.name,
    azurerm_resource_group.rg.name,
    azurerm_bastion_host.this.name,
  )
}

output "os_servicing_installer" {
  description = "Secret-free bash installer that installs or updates the OS servicing on an existing instance without reimaging it or touching the runner registration. Run it as root, e.g. `az vmss run-command invoke --command-id RunShellScript --scripts @installer.sh`."
  value       = module.os_servicing.installer
}

output "os_servicing_script_sha256" {
  description = "SHA-256 of the servicing script; compare with installed_script_sha256 from `/opt/gh-runner/gh-runner-servicing.sh status`."
  value       = module.os_servicing.script_sha256
}