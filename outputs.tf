locals {
  sensitive_output_keys = [
    "password",
    "password_hash",
    "private_key",
    "public_key",
    #"private_key_path",
    #"tenancy_ocid",
    #"compartment_ocid",
    #"user_ocid",
    "fingerprint",
    "setup_key",
    "tunnel_token",
    "site_id",
    "site_secret"
  ]
}


output "packages" {
  value       = local.packages
  description = "Installed package information."
}

output "snaps" {
  value       = local.snaps
  description = "Installed snap package information."
}

output "oci" {
  value = merge(
    { for key, value in local.oci : key => value if !contains(local.sensitive_output_keys, lower(key)) },
    { for key, value in local.oci : key => value != "" ? "**REDACTED**" : "" if contains(local.sensitive_output_keys, lower(key)) }
  )
  description = "OCI settings with credential values redacted."
}

output "user_data_lengths" {
  value       = {
                ascii       = length(local.cloud_init_rendered),
                base64_gzip = length(base64gzip(local.cloud_init_rendered))
                }
  description = "Length of the cloud-init user data."
}

output "stack" {
  value       = local.stack
  description = "Logical stack naming and DNS settings."
}

output "network" {
  value       = local.network
  description = "VCN and subnet network settings."
}

output "ssh" {
  value       = local.ssh
  description = "SSH access and key configuration grouped as one object."
}

output "vm" {
  value = merge(
    { for key, value in local.vm : key => value if !contains(local.sensitive_output_keys, lower(key)) },
    { for key, value in local.vm : key => value != "" ? "**REDACTED**" : "" if contains(local.sensitive_output_keys, lower(key)) }
  )
  description = "VM settings with password credentials redacted."
}

output "storage" {
  value       = local.storage
  description = "Block-volume mount configuration."
}

output "git" {
  value = merge(
    { for key, value in local.git : key => value if !contains(local.sensitive_output_keys, lower(key)) },
    { for key, value in local.git : key => value != "" ? "**REDACTED**" : "" if contains(local.sensitive_output_keys, lower(key)) }
  )
  description = "Git settings with sensitive credentials redacted."
}

output "dns" {
  value       = local.dns
  description = "Derived VCN, subnet, search-domain, and public-name settings."
}

output "wireguard" {
  value       = local.wireguard
  description = "WireGuard settings."
}

output "resource_names" {
  value       = local.resource_names
  description = "Terraform-managed OCI and network resource names."
}

output "vm_ssh_config_destinations" {
  value       = local.vm_ssh_config_destinations
  description = "Local paths for generated VM SSH configuration."
}

output "latest_version_ubuntu" {
  value       = local.latest_version_ubuntu
  description = "Latest available Ubuntu version."
}

output "image" {
  value       = local.image
  description = "Selected OCI image based on the provided/default image OCID."
}

output "block_mounts" {
  value       = local.block_mounts
  description = "List of block mount configurations."
}

output "ansible" {
  value       = local.ansible.playbooks
  description = "All ansible playbooks"
}

output "ansible_playbooks_conditional" {
  value       = local.ansible_playbooks_conditional
  description = "Conditional Ansible playbook configurations."
}


# output "localhosts" {
#   value = {
#     "v4_base" = local.lh_v4_base
#     "v4"      = local.lh_v4
#     "v6"      = local.lh_v6
#     "both"    = local.lh_both
#   }
#   description = "Localhost IP addresses for different network configurations."
# }

output "ssh_localforwards" {
  value       = {
          "tmp" = local.ssh_localforwards_tmp,
          "specified" = local.ssh_localforwards_specified,
          "localforwards" = local.ssh_localforwards,
          "ipv4" = local.ssh_localforwards_ipv4,
          "ipv6" = local.ssh_localforwards_ipv6,
          "other" = local.ssh_localforwards_other
        }
  description = "All SSH local forwards."
}

output "vm_defaults" {
  value       = local.vm_defaults
  description = "Default VM configurations."
}

output "ssh_defaults" {
  value       = local.ssh_defaults
  description = "Default SSH configurations."
}

output "instances" {
  value       = local.instances
  description = "All instance configurations."
}

output "selected_instance" {
  value       = { 
                "instance_name" = var.instance_name
                "lookup"        = local.this_instance_lookup
                "selected"      = local.this_instance
                }
  description = "Configuration of the selected instance."
}