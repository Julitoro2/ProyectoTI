terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
  }
}

provider "azurerm" {
  features {}
}

# 1. Grupo de recursos
resource "azurerm_resource_group" "n8n_rg" {
  name     = "n8n-resource-group"
  location = "Central US"
}

# 2. Red virtual y subred
resource "azurerm_virtual_network" "n8n_vnet" {
  name                = "n8n-vnet"
  address_space       = ["10.0.0.0/16"]
  location            = azurerm_resource_group.n8n_rg.location
  resource_group_name = azurerm_resource_group.n8n_rg.name
}

resource "azurerm_subnet" "n8n_subnet" {
  name                 = "n8n-subnet"
  resource_group_name  = azurerm_resource_group.n8n_rg.name
  virtual_network_name = azurerm_virtual_network.n8n_vnet.name
  address_prefixes     = ["10.0.1.0/24"]
}

# 3. IP pública
resource "azurerm_public_ip" "n8n_ip" {
  name                = "n8n-ip"
  location            = azurerm_resource_group.n8n_rg.location
  resource_group_name = azurerm_resource_group.n8n_rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
}


# 4. Interfaz de red
resource "azurerm_network_interface" "n8n_nic" {
  name                = "n8n-nic"
  location            = azurerm_resource_group.n8n_rg.location
  resource_group_name = azurerm_resource_group.n8n_rg.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.n8n_subnet.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.n8n_ip.id
  }
}

# 5. Máquina virtual
resource "azurerm_linux_virtual_machine" "n8n_vm" {
  name                = "n8n-vm"
  resource_group_name = azurerm_resource_group.n8n_rg.name
  location            = azurerm_resource_group.n8n_rg.location
  size                = "Standard_B1s"
  admin_username      = "ubuntu"
  network_interface_ids = [
    azurerm_network_interface.n8n_nic.id,
  ]

  admin_ssh_key {
    username   = "ubuntu"
    public_key = file("~/.ssh/id_rsa.pub")
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts"
    version   = "latest"
  }
}

# 6. Reglas de firewall (SSH y puerto n8n)
resource "azurerm_network_security_group" "n8n_nsg" {
  name                = "n8n-nsg"
  location            = azurerm_resource_group.n8n_rg.location
  resource_group_name = azurerm_resource_group.n8n_rg.name

  security_rule {
    name                       = "SSH"
    priority                   = 1001
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "n8n"
    priority                   = 1002
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "5678"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_interface_security_group_association" "n8n_nic_nsg" {
  network_interface_id      = azurerm_network_interface.n8n_nic.id
  network_security_group_id = azurerm_network_security_group.n8n_nsg.id
}

output "public_ip" {
  value = azurerm_public_ip.n8n_ip.ip_address
}
