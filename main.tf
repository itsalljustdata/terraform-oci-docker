terraform {
  required_version = ">= 1.5.0"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "9.13.0"
    }
    external = {
      source  = "hashicorp/external"
      version = ">= 2.4.2"
    }
    local = {
      source  = "hashicorp/local"
      version = ">= 2.9.1"
    }
  }
}

provider "oci" {
  tenancy_ocid     = local.oci.tenancy_ocid
  user_ocid        = local.oci.user_ocid
  fingerprint      = local.oci.fingerprint
  private_key_path = pathexpand(local.oci.private_key_path)
  region           = local.oci.region
}

data "oci_identity_compartments" "stack_compartment_lookup" {
  compartment_id = local.oci.tenancy_ocid

  filter {
    name   = "name"
    values = [local.resource_names.compartment]
  }
}

resource "oci_identity_compartment" "stack_compartment" {
  count = length(data.oci_identity_compartments.stack_compartment_lookup.compartments) == 0 ? 1 : 0

  compartment_id = local.oci.tenancy_ocid
  name           = local.resource_names.compartment
  description    = "Terraform-managed compartment for ${local.resource_names.compartment}"
  enable_delete  = false
}

resource "terraform_data" "timestamp" {
  input            = timestamp()
  triggers_replace = timestamp()
}

locals {
  vm_ssh_config_rendered = templatefile("${path.module}/templates/config_ssh.tftpl", {
    gen_timestamp           = terraform_data.timestamp.input
    ssh_aliases             = local.ssh_aliases
    ssh_aliases_ipv6        = local.ssh_aliases_ipv6
    ssh_user                = local.vm.user
    ssh_log_level           = local.ssh.ssh_log_level
    public_IPv4             = local.public_IPv4
    public_IPv6             = local.public_IPv6
    ssh_port                = local.ssh.public_port
    git                     = local.git
    ansible                 = local.ansible
    StrictHostKeyChecking   = lower(coalesce(local.ssh.StrictHostKeyChecking, "yes"))
    ssh_localforwards_ipv4  = local.ssh_localforwards_ipv4
    ssh_localforwards_ipv6  = local.ssh_localforwards_ipv6
    ssh_localforwards_other = local.ssh_localforwards_other
  })
  user_home_path = "/home/${local.vm.user}"
  user_owner_string = "${local.vm.user}:${local.vm.user}"

  # ansible_deploy_key = (
  #   local.ansible.enabled &&
  #   local.ansible.deploy_key_path != null &&
  #   trimspace(local.ansible.deploy_key_path) != ""
  #   ? trimspace(file(pathexpand(local.ansible.deploy_key_path)))
  #   : ""
  # )

  # ansible_deploy_key_filename = (
  #   local.ansible.deploy_key_path != null && trimspace(local.ansible.deploy_key_path) != ""
  #   ? split("/", trimspace(local.ansible.deploy_key_path))[length(split("/", trimspace(local.ansible.deploy_key_path))) - 1]
  #   : ""
  # )

  vm_ssh_config_destinations = merge(
    {
      user_config = pathexpand("~/.ssh/config.d/${local.this_vm_name}")
      output_file = "${path.module}/output/${local.this_vm_name}/ssh-config"
    },
    local.ansible_repo_hostname_safe != "" ? {
      ansible_config = pathexpand("~/.ssh/config.d/${local.ansible_repo_hostname_safe}.config.ansible")
    } : {}
  )

  # vm_ssh_config_files = local.ansible_repo_hostname_safe == "" ? {} : {
  #   "${local.ansible_repo_hostname_safe}.config.ansible" = {
  #     content = templatefile("${path.module}/templates/ansible.config.tftpl", {
  #       ansibleHostName = local.ansible_repo_hostname_safe
  #     })
  #     path        = "${local.user_home_path}/.ssh/config.d"
  #     owner       = local.user_owner_string
  #     permissions = "0600"
  #     defer       = true
  #   }
  #   "ansible_deploy_key" = {
  #     content     = jsonencode(local.ansible_deploy_key)
  #     path        = "${local.user_home_path}/.ssh"
  #     owner       = local.user_owner_string
  #     permissions = "0600"
  #     defer       = true
  # } }




  cloud_init_files_tmp = merge(
    {
      # "99-wireguard-forward.conf" = {
      #   content = templatefile("${path.module}/templates/99-wireguard-forward.conf.tftpl", {
      #     enabled = local.wireguard.enabled
      #   })
      #   path        = "/etc/sysctl.d"
      #   permissions = "0644"
      # }
      # "wg0.conf" = {
      #   content = templatefile("${path.module}/templates/wg0.conf.tftpl", {
      #     enabled = local.wireguard.enabled
      #     #public_key = local.wireguard_public_key
      #   })
      #   path        = local.wireguard_dir
      #   permissions = "0600"
      # }
      # "wg_generate_keys.sh" = {
      #   content = templatefile("${path.module}/templates/wg_generate_keys.sh.tftpl", {
      #     enabled  = local.wireguard.enabled
      #     base_dir = local.wireguard_dir
      #   })
      #   permissions  = "0755"
      #   runcmd_order = 90
      # }
      # "override.conf" = {
      #   content = templatefile("${path.module}/templates/wg_override.conf.tftpl", {
      #     enabled  = local.wireguard.enabled
      #     base_dir = local.wireguard_dir
      #   })
      #   path        = "/etc/systemd/system/wg-quick@wg0.service.d"
      #   permissions = "0600"
      # }
      "config" = {
        content     = "Include './config.d/*'"
        path        = ["/etc/skel/.ssh","${local.user_home_path}/.ssh"]
        permissions = "0644"
        owner       = ["root:root",local.user_owner_string]
        defer       = [false,true]
        comment     = "Include SSH config.d files"
      }
      ".config.dummy" = {
        content     = ""
        path        = ["/etc/skel/.ssh/config.d","${local.user_home_path}/.ssh"]
        permissions = "0644"
        defer       = [false,true]
        comment     = "dummy file for SSH (so folder config.d exists)"
      }
      ".bash_aliases" = {
        content     = templatefile("${path.module}/templates/.bash_aliases.tftpl", {
          aliases = local.aliases
        })
        path        = [
                      "/etc/skel",
                       local.user_home_path
                      ]
        permissions = "0644"
        defer       = [false,true]
        comment     = "bash aliases"
      }
      "ocfs2-setup.sh" = {
        content = templatefile("${path.module}/templates/ocfs2-setup.sh.tftpl", {
          block_vol_mounts = local.storage.block_vol_mounts
        })
        path         = "/usr/local/sbin"
        permissions  = "0755"
        defer        = false
        runcmd_order = -20
        comment      = "Setup OCFS2 cluster"
      }
      "gitFetch.sh" = {
        content = templatefile("${path.module}/templates/gitFetch.sh.tftpl", {
          ansible           = local.ansible
          ansible_repo_name = local.ansible_repo_name
        })
        permissions  = "0755"
        path         = "/var/local/cloud-init/ansible"
        owner        = local.user_owner_string
        defer        = true
        runcmd_order = -10
        runcmd_user  = local.vm.user
        comment      = "Fetch Git repository (via ansible) for Ansible playbooks"
      }
      "${local.ansible_repo_name}.sh" = {
        content = templatefile("${path.module}/templates/cloud-init-playbooks.sh.tftpl", {
          ansible           = local.ansible
          ansible_repo_name = local.ansible_repo_name
          vm_user           = local.vm.user
        })
        permissions = "0755"
        path        = "/var/local/cloud-init/ansible"
        owner       = local.user_owner_string
        defer       = true
        comment     = "Run cloud-init playbooks for ${local.ansible_repo_name}"
      }
      "${local.ansible_repo_name}.json" = {
        content = templatefile("${path.module}/templates/cloud-init-playbooks.json.tftpl", {
          ansible           = local.ansible
        })
        permissions = "0644"
        path        = "/var/local/cloud-init/ansible/${local.ansible_repo_name}"
        owner       = local.user_owner_string
        defer       = true
        comment     = "playbooks (in order) as defined for ${local.ansible_repo_name}"
      }

    },
    # local.ansible.enabled ? local.vm_ssh_config_files : {}
  )

  file_defaults_exec = {
    content      = ""
    permissions  = "0755"
    path         = "/usr/local/sbin"
    owner        = "root:root"
    defer        = false
    runcmd_order = null
    runcmd_user  = null
    comment      = null
  }

  file_defaults_non_exec = {
    content      = ""
    permissions  = "0644"
    path         = local.user_home_path
    owner        = local.user_owner_string
    defer        = true
    runcmd_order = null
    runcmd_user  = null
    comment      = null
  }

  executable_suffixes = ["sh", "py", "ps1"]

  executable_file_regex = format("\\.(%s)$", join("|", local.executable_suffixes))

  cloud_init_file_is_executable = {
    for name, file in local.cloud_init_files_tmp : name => can(regex(local.executable_file_regex, name))
  }

  cloud_init_files_tmp2 = {
    for name, file in local.cloud_init_files_tmp : name => merge({name = name},merge(
      local.cloud_init_file_is_executable[name] ? local.file_defaults_exec : local.file_defaults_non_exec,
      file
    ))
  }

  user_home_paths = flatten([
    for p in [local.user_home_path] : [p, "${p}/"]
  ])

  # Explode out cloud init file paths and normalize attributes for each path
  cloud_init_files_tmp3 = {
    for name, file in local.cloud_init_files_tmp2 : name => merge(file, {
      path = flatten([file.path])
      defer = can(tolist(file.defer)) ? tolist(file.defer) : [
        for fp in flatten([file.path]) : file.defer || startswith(fp, "/home")
      ]
      owner = can(tolist(file.owner)) ? tolist(file.owner) : [
        for fp in flatten([file.path]) : anytrue([
          for hp in local.user_home_paths : startswith(fp, hp)
        ]) ? local.user_owner_string : file.owner
      ]
      permissions = can(tolist(file.permissions)) ? tolist(file.permissions) : [
        for fp in flatten([file.path]) : file.permissions
      ]
      name = can(tolist(file.name)) ? tolist(file.name) : [
        for fp in flatten([file.path]) : file.name
      ]
    })
  }

  cloud_init_files = {
    for name, file in local.cloud_init_files_tmp3 : name => {
      comment         = file.comment
      runcmd_order    = file.runcmd_order
      runcmd_user     = file.runcmd_user
      runcmd_filepath = file.runcmd_order == null ? null : join("/", [file.path[0], file.name[0]])
      content         = file.content
      paths = [
        for ix, fp in file.path : {
          index       = ix
          path        = fp
          name        = file.name[ix]
          filepath    = join("/", [fp, file.name[ix]])
          permissions = file.permissions[ix]
          owner       = file.owner[ix]
          defer       = file.defer[ix]
        }
      ]
    }
  }

  runcmd_files = sort([
    for name, file in local.cloud_init_files :
    format("%010d:%s", file.runcmd_order, name)
    if try(file.runcmd_order, null) != null
  ])

  runcmd_files_sorted = [
    for item in local.runcmd_files :
    split(":", item)[1]
  ]

  theUsers = var.set_root_password ? ["root", local.vm.user] : [local.vm.user]

  cloud_init_rendered = templatefile("${path.module}/templates/cloud-config.yaml.tftpl", {
    packages = local.packages
    cloud_init_files = {
      for name, file in local.cloud_init_files : name => file
      if trimspace(try(file.content, "")) != ""
    }
    runcmd_files = local.runcmd_files_sorted


    theUsers               = local.theUsers
    vm_user                = local.vm.user
    vm_timezone            = local.vm.timezone
    vm_password            = local.vm.password # Pass this as null (if you want to set with the hashed password instead)
    vm_password_hash       = try(trimspace(local.vm.password_hash), "") != "" ? trimspace(local.vm.password_hash) : module.sha512_password[0].hash
    vm_ssh_authorized_keys = local.ssh_public_keys_content
    git                    = local.git
    ansible                = local.ansible
    ansible_repo_name      = local.ansible_repo_name
    encode_files           = var.encode_files_in_cloud_init
    block_vols             = local.block_mounts
    snaps                  = local.snaps
    local_ipv4_subnet      = local.network.subnet_cidr_block
  })

  exclude_files = []

  vm_output_files = merge(
    {
      for name, file in local.cloud_init_files :
      name => {
        content         = file.content
        filename        = "${path.module}/output/${local.this_vm_name}/${coalesce(try(file.name, null), name)}"
        file_permission = coalesce(try(file.permissions, null), "0755")
        comment         = coalesce(try(file.comment, null), "")
        
      }
      if trimspace(try(file.content, "")) != "" &&
      !contains(local.exclude_files, name)
    },
    {
      "cloud-config.yaml" = {
        content         = local.cloud_init_rendered
        filename        = "${path.module}/output/${local.this_vm_name}/cloud-config.yaml"
        file_permission = "0644"
      }
    },
    { "TestConnect.ps1" = {
      content = templatefile("${path.module}/templates/TestConnect.ps1.tftpl", {
        vm_name  = local.this_vm_name
        publicIP = compact([local.public_IPv6, local.public_IPv4])
        ssh_port = local.ssh.public_port
      })
      filename        = "${path.module}/output/${local.this_vm_name}/TestConnect.ps1"
      file_permission = "0644"
      }
    },
    {
      for destination_name, destination_filename in local.vm_ssh_config_destinations :
      "ssh-config-${destination_name}" => {
        content         = local.vm_ssh_config_rendered
        filename        = destination_filename
        file_permission = "0644"
      }
    }
  )

  query = {
    yaml = local.cloud_init_rendered
  }
}

## ==========================================
## 1. CORE NETWORKING LAYER
## ==========================================

locals {
  managed_subnet_ipv6_cidr = local.external_vcn_ocid == "" && local.network.ipv6_enabled ? cidrsubnet(
    oci_core_vcn.stack_vcn[0].ipv6cidr_blocks[0],
    8,
    0
  ) : null
}

resource "oci_core_vcn" "stack_vcn" {
  count = local.external_vcn_ocid == "" ? 1 : 0

  cidr_blocks    = local.network.vcn_cidr_blocks
  compartment_id = local.compartment_id
  display_name   = local.resource_names.vcn
  dns_label      = local.dns.vcn_label
  is_ipv6enabled = local.network.ipv6_enabled
}

resource "oci_core_internet_gateway" "internet_gateway" {
  count = local.external_vcn_ocid == "" ? 1 : 0

  compartment_id = local.compartment_id
  vcn_id         = oci_core_vcn.stack_vcn[0].id
  display_name   = local.resource_names.internet_gateway
  enabled        = true
}

resource "oci_core_default_route_table" "default_route_table" {
  count = local.external_vcn_ocid == "" ? 1 : 0

  compartment_id             = local.compartment_id
  manage_default_resource_id = oci_core_vcn.stack_vcn[0].default_route_table_id
  display_name               = local.resource_names.route_table

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.internet_gateway[0].id
    route_type        = "STATIC"
  }

  dynamic "route_rules" {
    for_each = local.network.ipv6_enabled ? [1] : []
    content {
      destination       = "::/0"
      destination_type  = "CIDR_BLOCK"
      network_entity_id = oci_core_internet_gateway.internet_gateway[0].id
      route_type        = "STATIC"
    }
  }
}

resource "oci_core_default_dhcp_options" "default_dhcp" {
  count = local.external_vcn_ocid == "" ? 1 : 0

  compartment_id             = local.compartment_id
  manage_default_resource_id = oci_core_vcn.stack_vcn[0].default_dhcp_options_id
  display_name               = local.resource_names.dhcp_options
  domain_name_type           = "CUSTOM_DOMAIN"

  options {
    server_type = "VcnLocalPlusInternet"
    type        = "DomainNameServer"
  }

  options {
    search_domain_names = [local.dns.search_domain]
    type                = "SearchDomain"
  }
}

## ==========================================
## 2. SECURITY LIST RULES
## ==========================================

resource "oci_core_default_security_list" "security_list" {
  count = local.external_vcn_ocid == "" ? 1 : 0

  compartment_id             = local.compartment_id
  manage_default_resource_id = oci_core_vcn.stack_vcn[0].default_security_list_id
  display_name               = local.resource_names.security_list

  egress_security_rules {
    destination      = "0.0.0.0/0"
    destination_type = "CIDR_BLOCK"
    protocol         = "all"
    stateless        = false
  }

  dynamic "egress_security_rules" {
    for_each = local.network.ipv6_enabled ? [1] : []
    content {
      destination      = "::/0"
      destination_type = "CIDR_BLOCK"
      protocol         = "all"
      stateless        = false
    }
  }

  ingress_security_rules {
    description = "Allow all traffic from the local IPv4 subnet"
    protocol    = "all"
    source      = local.network.subnet_cidr_block
    source_type = "CIDR_BLOCK"
    stateless   = false
  }

  dynamic "ingress_security_rules" {
    for_each = local.network.ipv6_enabled ? [1] : []
    content {
      description = "Allow all traffic from the local IPv6 subnet"
      protocol    = "all"
      source      = local.managed_subnet_ipv6_cidr
      source_type = "CIDR_BLOCK"
      stateless   = false
    }
  }

  dynamic "ingress_security_rules" {
    for_each = length(local.network.vcn_cidr_blocks) > 0 ? local.network.vcn_cidr_blocks : []
    content {
      description = "Allow SSH from inside the VCN on the standard port"
      protocol    = "6"
      source      = ingress_security_rules.value
      source_type = "CIDR_BLOCK"
      stateless   = false
      tcp_options {
        max = 22
        min = 22
      }
    }
  }

  dynamic "ingress_security_rules" {
    for_each = length(local.ssh.ssh_allowed_ipv4_cidrs) > 0 ? local.ssh.ssh_allowed_ipv4_cidrs : []
    content {
      description = "Allow SSH from the configured external CIDR range on the public SSH port only"
      protocol    = "6"
      source      = ingress_security_rules.value
      source_type = "CIDR_BLOCK"
      stateless   = false
      tcp_options {
        max = local.ssh.public_port
        min = local.ssh.public_port
      }
    }
  }

  dynamic "ingress_security_rules" {
    for_each = local.network.ipv6_enabled ? local.ssh.ssh_allowed_ipv6_cidrs : []
    content {
      description = "Allow IPv6 SSH from the configured external CIDR range on the public SSH port"
      protocol    = "6"
      source      = ingress_security_rules.value
      source_type = "CIDR_BLOCK"
      stateless   = false
      tcp_options {
        max = local.ssh.public_port
        min = local.ssh.public_port
      }
    }
  }

  dynamic "ingress_security_rules" {
    for_each = var.allow_ping && local.network.ipv6_enabled ? [1] : []
    content {
      description = "Allow ICMPv6"
      protocol    = "58"
      source      = "::/0"
      source_type = "CIDR_BLOCK"
      stateless   = false
    }
  }

  ingress_security_rules {
    protocol    = "1"
    source      = "0.0.0.0/0"
    source_type = "CIDR_BLOCK"
    stateless   = false
    icmp_options {
      type = 3
      code = 4
    }
  }


  dynamic "ingress_security_rules" {
    for_each = var.allow_ping ? local.ssh.ssh_allowed_ipv4_cidrs : []
    content {
      description = "Allow IPv4 ICMP ping"
      protocol    = "1"
      source      = ingress_security_rules.value
      source_type = "CIDR_BLOCK"
      stateless   = false
    }
  }

  dynamic "ingress_security_rules" {
    for_each = var.allow_ping && local.network.ipv6_enabled ? local.ssh.ssh_allowed_ipv6_cidrs : []
    content {
      description = "Allow IPv6 ICMP ping"
      protocol    = "58"
      source      = ingress_security_rules.value
      source_type = "CIDR_BLOCK"
      stateless   = false
    }
  }

}

resource "oci_core_subnet" "public_subnet" {
  count = local.external_vcn_ocid == "" ? 1 : 0

  cidr_block        = local.network.subnet_cidr_block
  compartment_id    = local.compartment_id
  vcn_id            = oci_core_vcn.stack_vcn[0].id
  route_table_id    = oci_core_default_route_table.default_route_table[0].id
  security_list_ids = [oci_core_default_security_list.security_list[0].id]
  ipv6cidr_block    = local.managed_subnet_ipv6_cidr
  dns_label         = local.dns.subnet_label
}

data "oci_core_volume" "block_mount_volumes" {
  for_each  = { for mount in local.storage.block_vol_mounts : mount.ocid => mount }
  volume_id = each.key
}

resource "oci_core_volume_attachment" "block_volume_attachments" {
  for_each = { for mount in local.storage.block_vol_mounts : mount.path => mount }

  attachment_type                   = "iscsi"
  instance_id                       = oci_core_instance.compute_instance.id
  volume_id                         = each.value.ocid
  is_agent_auto_iscsi_login_enabled = true
  is_shareable                      = coalesce(try(each.value.is_shareable, null), true)
}

data "oci_core_vnic_attachments" "vm_vnic_attachments" {
  count          = 1
  compartment_id = local.compartment_id
  instance_id    = oci_core_instance.compute_instance.id
}

data "oci_core_private_ips" "vm_private_ip" {
  count   = 1
  vnic_id = data.oci_core_vnic_attachments.vm_vnic_attachments[0].vnic_attachments[0].vnic_id
}

resource "oci_core_public_ip" "vm_reserved_ip" {
  count          = local.vm.create_reserved_ip ? 1 : 0
  compartment_id = local.compartment_id
  display_name   = local.resource_names.vm_ip
  lifetime       = "RESERVED"
  private_ip_id  = data.oci_core_private_ips.vm_private_ip[0].private_ips[0].id

}

## ==========================================
## 4. COMPUTE INSTANCE DEFINITION
## ==========================================

resource "oci_core_instance" "compute_instance" {
  compartment_id      = local.compartment_id
  availability_domain = data.oci_identity_availability_domains.ads.availability_domains[0].name
  display_name        = local.resource_names.vm_instance
  shape               = local.vm.shape
  defined_tags = {
    "git.commit"     = local.git.commit
    "git.remote_url" = local.git.remote_url
    "git.source"     = local.git.source
    "git.is_dirty"   = local.git.is_dirty
  }

  create_vnic_details {
    # OCI does not allow a single private IP to have both an auto-assigned public IP
    # and a separate reserved public IP. When using oci_core_public_ip.vm_reserved_ip,
    # leave the VNIC without an ephemeral public IP to avoid 409 conflicts.
    assign_ipv6ip          = local.network.ipv6_enabled
    assign_public_ip       = !local.vm.create_reserved_ip
    private_ip             = trimspace(local.vm.private_ip) != "" ? trimspace(local.vm.private_ip) : null
    display_name           = local.resource_names.primary_vnic
    hostname_label         = lower(local.this_vm_name)
    subnet_id              = local.public_subnet_id
    skip_source_dest_check = true
  }

  dynamic "shape_config" {
    for_each = strcontains(local.vm.shape, ".Flex") ? [1] : []

    content {
      ocpus         = try(local.vm.shape_config.ocpus, null)
      memory_in_gbs = try(local.vm.shape_config.memory_in_gbs, null)
    }
  }

  source_details {
    source_type             = "image"
    source_id               = local.vm.image_ocid
    boot_volume_vpus_per_gb = 10
    # boot_volume_size_in_gbs = 47
  }  
  
  launch_options {
    network_type                        = "PARAVIRTUALIZED"
    is_pv_encryption_in_transit_enabled = true
  }

  metadata = {
    user_data  = base64gzip(local.cloud_init_rendered)
    git_commit = local.git.commit
    git_remote = local.git.remote_url
    git_source = local.git.source
    git_dirty  = local.git.is_dirty
  }

  agent_config {
    are_all_plugins_disabled = false
    is_management_disabled   = false
    is_monitoring_disabled   = false

    plugins_config {
      name          = "Block Volume Management"
      desired_state = "ENABLED"
    }
    plugins_config {
      name          = "Custom Logs Monitoring"
      desired_state = "ENABLED"
    }
    plugins_config {
      name          = "Management Agent"
      desired_state = "ENABLED"
    }
    plugins_config {
      name          = "Vulnerability Scanning"
      desired_state = "ENABLED"
    }
  }

  instance_options {
    are_legacy_imds_endpoints_disabled = true
  }

  availability_config {
    recovery_action = "RESTORE_INSTANCE"
  }

  lifecycle {
    precondition {
      condition = (
        trimspace(local.vm.private_ip) == "" ||
        (
          (
            tonumber(split(".", trimspace(local.vm.private_ip))[0]) * 16777216 +
            tonumber(split(".", trimspace(local.vm.private_ip))[1]) * 65536 +
            tonumber(split(".", trimspace(local.vm.private_ip))[2]) * 256 +
            tonumber(split(".", trimspace(local.vm.private_ip))[3])
          ) >= (
            tonumber(split(".", cidrhost(trimspace(local.network.subnet_cidr_block), 0))[0]) * 16777216 +
            tonumber(split(".", cidrhost(trimspace(local.network.subnet_cidr_block), 0))[1]) * 65536 +
            tonumber(split(".", cidrhost(trimspace(local.network.subnet_cidr_block), 0))[2]) * 256 +
            tonumber(split(".", cidrhost(trimspace(local.network.subnet_cidr_block), 0))[3])
          ) &&
          (
            tonumber(split(".", trimspace(local.vm.private_ip))[0]) * 16777216 +
            tonumber(split(".", trimspace(local.vm.private_ip))[1]) * 65536 +
            tonumber(split(".", trimspace(local.vm.private_ip))[2]) * 256 +
            tonumber(split(".", trimspace(local.vm.private_ip))[3])
          ) <= (
            tonumber(split(".", cidrhost(trimspace(local.network.subnet_cidr_block), -1))[0]) * 16777216 +
            tonumber(split(".", cidrhost(trimspace(local.network.subnet_cidr_block), -1))[1]) * 65536 +
            tonumber(split(".", cidrhost(trimspace(local.network.subnet_cidr_block), -1))[2]) * 256 +
            tonumber(split(".", cidrhost(trimspace(local.network.subnet_cidr_block), -1))[3])
          )
        )
      )
      error_message = "vm.private_ip must belong to network.subnet_cidr_block (${coalesce(local.network.subnet_cidr_block, "unset")})."
    }
  }

}

resource "local_file" "vm_output_files" {
  for_each = local.vm_output_files

  content         = each.value.content
  filename        = each.value.filename
  file_permission = each.value.file_permission
}


data "oci_core_images" "all" {
  compartment_id = local.compartment_id
  shape          = local.vm_tmp.shape
  state          = "AVAILABLE"
  sort_by        = "TIMECREATED"
  sort_order     = "DESC"
}

data "oci_identity_availability_domains" "ads" {
  compartment_id = local.compartment_id
}

module "git_info" {
  source   = "./modules/git-info"
  repo_dir = path.module
}

module "sha512_password" {
  count    = try(trimspace(local.vm.password), "") != "" ? 1 : 0
  source   = "./modules/sha512-password"
  password = local.vm.password
  rounds   = 4096
}


locals {
  wireguard_dir = length(local.storage.block_vol_mounts) > 0 ? join("/", [
    local.storage.block_vol_mounts[0].path,
    local.this_vm_name,
    "wireguard"
  ]) : "/etc/wireguard"

  ansible_repo_hostname_safe = try(trimspace(local.ansible_repo_hostname), "")
}

resource "oci_logging_log_group" "subnet_access" {
  count          = var.log_subnet_access ? 1 : 0
  compartment_id = local.compartment_id
  display_name   = "${local.resource_names.subnet}-flow-logs"
  description    = "Flow logs for ${local.resource_names.subnet}"
}

resource "oci_logging_log" "subnet_access" {
  count        = var.log_subnet_access ? 1 : 0
  log_group_id = oci_logging_log_group.subnet_access[0].id
  log_type     = "SERVICE"
  display_name = "${local.resource_names.subnet}-flow-log"
  is_enabled   = true

  configuration {
    source {
      category    = "all"
      resource    = local.public_subnet_id
      service     = "flowlogs"
      source_type = "OCISERVICE"
    }
  }

  retention_duration = 30
}

data "oci_core_subnets" "existing_subnets" {
  count          = local.external_vcn_ocid != "" ? 1 : 0
  compartment_id = local.compartment_id
  vcn_id         = local.external_vcn_ocid

  filter {
    name   = "cidr_block"
    values = [local.network.subnet_cidr_block]
  }
}

locals {
  external_vcn_ocid = local.vm.vcn_ocid != null ? trimspace(local.vm.vcn_ocid) : ""

  public_subnet_id = local.external_vcn_ocid != "" ? try(
    data.oci_core_subnets.existing_subnets[0].subnets[0].id,
    ""
  ) : try(oci_core_subnet.public_subnet[0].id, "")
}
