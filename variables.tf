variable "instance_name" {
  type        = string
  description = "Name of the OCI instance. This is used if the stack name is not specified. It should match the instance name in the 'instances' map."
  default     = "docker"
}

variable "defaults" {
  type = object({
    instance = object({
                user = optional(string,"ubuntu")
                password      = optional(string,"")
                password_hash = optional(string,"")
                private_ip = optional(string,"")
                ssh_public_port = optional(number,22)
                ssh_aliases = optional(list(string),[])
                shape         = optional(string)
                shape_config = optional(object({
                   ocpus         = number
                   memory_in_gbs = number
                }), null)
              })
            })
  default = {
    instance = {
      user = "ubuntu"
      password = ""
      password_hash = ""
      private_ip = ""
      ssh_public_port = 22
      ssh_aliases = []
      shape = null
      shape_config = null
    }
  }
  }


variable "instances" {
  type = map(object({
    user = optional(string,"ubuntu")
    password        = optional(string,"")
    password_hash   = optional(string,"")
    private_ip      = optional(string,"")
    ssh_public_port = optional(number,22)
    ssh_aliases     = optional(list(string),[])
    shape           = optional(string)
    shape_config    = optional(object({    
                          ocpus         = number
                          memory_in_gbs = number
                        }), null),
  }))
  description = "Map of instance names to their private IP addresses."
}

variable "vcn_ocid" {
  type        = string
  description = "OCID of the VCN."
  default     = ""
}

variable "encode_files_in_cloud_init" {
  type        = bool
  description = "Enable or disable writing b64 encoded files within cloud-init."
  default     = false
}
variable "set_root_password" {
  type        = bool
  description = "Enable or disable setting the root password (same as for 'user')within cloud-init."
  default     = false
}
variable "allow_ping" {
  type        = bool
  description = "Enable or disable allowing ICMP ping to the VM (same CIDRs as SSH access)."
  default     = true
}
variable "log_subnet_access" {
  type        = bool
  description = "Enable or disable logging of subnet access attempts."
  default     = false
}
variable "locale" {
  type        = string
  description = "System locale to configure on the VM."
  default     = "en_AU.UTF-8"
}

variable "snaps" {
  type        = list(string)
  description = "List of snap commands to run on the VM."
  default     = []
}

variable "ssh_localforwards" {
  type = list(object({
    remote_port = number
    local_port  = optional(number)
    remote_host = optional(string)
  }))
  description = "List of local port forwards for SSH."
  default     = []
}

variable "oci" {
  type = object({
    tenancy_ocid     = optional(string)
    compartment_ocid = optional(string)
    region           = optional(string)
    user_ocid        = optional(string)
    fingerprint      = optional(string)
    private_key_path = optional(string)
  })
  description = "OCI authentication and region settings grouped into one object."
}

variable "packages" {
  type        = list(string)
  description = "List of packages to install on the VM."
}

variable "stack" {
  type = object({
    prefix            = optional(string)
    name              = optional(string)
    domain_suffix     = optional(string)
    vcn_dns_prefix    = optional(string)
    dns_prefix_subnet = optional(string)
  })
  description = "Logical grouping for stack naming and DNS metadata."
}

variable "network" {
  type = object({
    vcn_cidr_blocks   = optional(list(string))
    subnet_cidr_block = optional(string)
    ipv6_enabled      = optional(bool)
  })
  description = "Logical grouping for the VCN and subnet CIDR values."

  validation {
    condition = (
      trimspace(coalesce(var.network.subnet_cidr_block, "")) == "" ||
      length(coalesce(var.network.vcn_cidr_blocks, [])) == 0 ||
      anytrue([
        for vcn_cidr in coalesce(var.network.vcn_cidr_blocks, []) :
        can(cidrhost(trimspace(vcn_cidr), 0)) &&
        can(cidrhost(trimspace(var.network.subnet_cidr_block), 0)) &&
        can(cidrhost(trimspace(var.network.subnet_cidr_block), -1)) &&
        (
          (
            tonumber(split(".", cidrhost(trimspace(var.network.subnet_cidr_block), 0))[0]) * 16777216 +
            tonumber(split(".", cidrhost(trimspace(var.network.subnet_cidr_block), 0))[1]) * 65536 +
            tonumber(split(".", cidrhost(trimspace(var.network.subnet_cidr_block), 0))[2]) * 256 +
            tonumber(split(".", cidrhost(trimspace(var.network.subnet_cidr_block), 0))[3])
          ) >= (
            tonumber(split(".", cidrhost(trimspace(vcn_cidr), 0))[0]) * 16777216 +
            tonumber(split(".", cidrhost(trimspace(vcn_cidr), 0))[1]) * 65536 +
            tonumber(split(".", cidrhost(trimspace(vcn_cidr), 0))[2]) * 256 +
            tonumber(split(".", cidrhost(trimspace(vcn_cidr), 0))[3])
          )
        ) &&
        (
          (
            tonumber(split(".", cidrhost(trimspace(var.network.subnet_cidr_block), -1))[0]) * 16777216 +
            tonumber(split(".", cidrhost(trimspace(var.network.subnet_cidr_block), -1))[1]) * 65536 +
            tonumber(split(".", cidrhost(trimspace(var.network.subnet_cidr_block), -1))[2]) * 256 +
            tonumber(split(".", cidrhost(trimspace(var.network.subnet_cidr_block), -1))[3])
          ) <= (
            tonumber(split(".", cidrhost(trimspace(vcn_cidr), -1))[0]) * 16777216 +
            tonumber(split(".", cidrhost(trimspace(vcn_cidr), -1))[1]) * 65536 +
            tonumber(split(".", cidrhost(trimspace(vcn_cidr), -1))[2]) * 256 +
            tonumber(split(".", cidrhost(trimspace(vcn_cidr), -1))[3])
          )
        )
      ])
    )
    error_message = "network.subnet_cidr_block must be contained within at least one network.vcn_cidr_blocks entry."
  }
}

variable "ssh" {
  type = object({
    public_key_files       = optional(list(string))
    public_port            = optional(number)
    ssh_allowed_ipv4_cidrs = optional(list(string))
    ssh_allowed_ipv6_cidrs = optional(list(string))
    ssh_log_level          = optional(string)
    ssh_aliases            = optional(list(string))
    firewall_command       = optional(string)
    StrictHostKeyChecking  = optional(string)
  })
  description = "Logical grouping for SSH access and key configuration. Public SSH access is controlled by ssh_allowed_ipv4_cidrs."
  default = {
    public_key_files       = ["~/.ssh/id_ed25519.pub"]
    public_port            = 22
    ssh_allowed_ipv4_cidrs = ["0.0.0.0/0"]
    ssh_allowed_ipv6_cidrs = ["::/0"]
    ssh_log_level          = "INFO"
    ssh_aliases            = []
    firewall_command       = "ufw"
    StrictHostKeyChecking  = "accept-new"
  }
  validation {
    condition     = coalesce(var.ssh.public_port, 22) >= 1 && coalesce(var.ssh.public_port, 22) <= 65535 && floor(coalesce(var.ssh.public_port, 22)) == coalesce(var.ssh.public_port, 22)
    error_message = "ssh.public_port must be a valid TCP/UDP port integer between 1 and 65535."
  }

  validation {
    condition     = contains(["ufw", "firewalld"], coalesce(var.ssh.firewall_command, "ufw"))
    error_message = "ssh.firewall_command must be either \"ufw\" or \"firewalld\"."
  }
}

variable "aliases" {
  type = list(object({
    name  = string
    value = string
  }))
  description = "List of aliases for the deployment."
  default = []
}

variable "vm" {
  type = object({
    user          = optional(string)
    password      = optional(string)
    password_hash = optional(string)
    timezone      = optional(string)
    image_ocid    = optional(string)
    vcn_ocid      = optional(string)
    shape         = optional(string)
    shape_config = optional(object({
      ocpus         = number
      memory_in_gbs = number
    }))
    create_reserved_ip = optional(bool)
    private_ip = optional(string)
  })
  description = "Logical grouping for the VM login, OS timezone, OCI image, shape, and flexible-shape sizing."

  validation {
    condition = (
      can(regex("^VM\\.Standard\\.[A-Za-z0-9.]+$", coalesce(var.vm.shape, "VM.Standard.E2.1.Micro"))) &&
      (
        (!strcontains(coalesce(var.vm.shape, "VM.Standard.E2.1.Micro"), ".Flex") &&
        (var.vm.shape_config == null || (var.vm.shape_config.ocpus == null && var.vm.shape_config.memory_in_gbs == null))) ||
        (strcontains(coalesce(var.vm.shape, "VM.Standard.E2.1.Micro"), ".Flex") &&
          var.vm.shape_config != null &&
          var.vm.shape_config.ocpus > 0 &&
        var.vm.shape_config.memory_in_gbs > 0)
      )
    )
    error_message = "For non-flex shapes, leave shape_config unset. For .Flex shapes, include a positive shape_config with ocpus and memory_in_gbs values."
  }

  validation {
    condition = (
      (try(trimspace(var.vm.password), "") != "") !=
      (try(trimspace(var.vm.password_hash), "") != "")
    )
    error_message = "Set exactly one of vm.password or vm.password_hash, but not both."
  }

  validation {
    condition     = try(trimspace(var.vm.password_hash), "") == "" || can(regex("^\\$6\\$", try(trimspace(var.vm.password_hash), "")))
    error_message = "vm.password_hash must be a SHA-512 crypt hash beginning with $6$."
  }

  validation {
    condition = (
      var.vm.private_ip == null ||
      trimspace(var.vm.private_ip) == "" ||
      (
        can(regex("^[0-9]{1,3}(\\.[0-9]{1,3}){3}$", trimspace(var.vm.private_ip))) &&
        alltrue([
          for octet in split(".", trimspace(var.vm.private_ip)) :
          tonumber(octet) >= 0 && tonumber(octet) <= 255
        ])
      )
    )
    error_message = "vm.private_ip must be null, an empty string, or a valid IPv4 address in dotted-decimal format."
  }
}

variable "mount_block_vols_playbook_name" {
  type        = string
  description = "The Ansible playbook to mount block volumes."
}

variable "ssh_config_playbook_name" {
  type        = string
  description = "The Ansible playbook to configure SSH."
}

variable "storage" {
  type = object({
    block_vol_mounts = optional(list(object({
      ocid          = string
      device        = string
      path          = string
      fs_type       = string
      mount_options = list(string)
      format        = bool
      is_shareable  = optional(bool)
      ocfs2 = optional(object({
        cluster_name  = string
        cluster_peers = optional(list(object({
          name   = string
          ip = string
        })))
      }))
    })))
  })
  description = "Logical grouping for OCI block volume attachments and mount configuration. Each entry must include the attached device path that the instance will mount."

  validation {
    condition = alltrue([
      for mount in coalesce(var.storage.block_vol_mounts, []) :
      mount.ocfs2 == null || (
        mount.ocfs2.cluster_name == null || trimspace(mount.ocfs2.cluster_name) != ""
      )
    ])
    error_message = "OCFS2 block volume mounts require a non-empty cluster_name"
  }

  validation {
    condition = alltrue([
      for mount in coalesce(var.storage.block_vol_mounts, []) :
      trimspace(mount.fs_type) == "ocfs2" || mount.ocfs2 == null
    ])
    error_message = "storage.block_vol_mounts ocfs2 metadata must be null when fs_type is not ocfs2."
  }
}

variable "ansible" {
  type = object({
    enabled = optional(bool)
    # deploy_key_path = optional(string)
    repository = optional(string)
    branch = optional(string)
    playbooks = optional(list(object({
      name = string
      vars = optional(list(object({
        key   = string
        value = any
      })))
      run_order = optional(number)
    })))
    run_individually = optional(bool)
    # deploy_key = optional(string)
  })
  description = "Optional Ansible settings for the VM."

  validation {
    condition = (
      (try(trimspace(var.ansible.repository), "") != "") ==
      (length(coalesce(var.ansible.playbooks, [])) > 0) &&
      (length(coalesce(var.ansible.playbooks, [])) == 0 || alltrue([
        for pb in coalesce(var.ansible.playbooks, []) : trimspace(pb.name) != ""
      ]))
    )
    error_message = "When ansible.repository is set, ansible.playbooks must contain at least one entry; when repository is unset, playbooks must be empty or null."
  }

  validation {
    condition = (
      length([
        for pb in coalesce(var.ansible.playbooks, []) :
        pb.name
        if trimspace(pb.name) != ""
      ]) == length(coalesce(var.ansible.playbooks, []))
    )
    error_message = "ansible.playbooks cannot contain blank or whitespace-only entries."
  }
}
variable "wireguard" {
  type = object({
    enabled = optional(bool)
    # public_key = optional(string)
  })
  description = "Optional WireGuard settings for the VM."
}

variable "cloudflared" {
  type = object({
    enabled      = optional(bool)
    tunnel_token = optional(string)
  })
  description = "Optional Cloudflared settings for the VM."

  validation {
    condition     = !(coalesce(var.cloudflared.enabled, false)) || trimspace(coalesce(var.cloudflared.tunnel_token, "")) != ""
    error_message = "cloudflared.tunnel_token is required when cloudflared.enabled is true."
  }
}


variable "netbird" {
  type = object({
    enabled    = optional(bool)
    setup_key  = optional(string)
    extra_args = optional(string)
  })
  description = "Optional Netbird settings for the VM."

  validation {
    condition     = !(coalesce(var.netbird.enabled, false)) || trimspace(coalesce(var.netbird.setup_key, "")) != ""
    error_message = "netbird.setup_key is required when netbird.enabled is true."
  }
}

variable "pangolin" {
  type = object({
    enabled = optional(bool)

    dashboard_url = optional(string)
    base_domain   = optional(string)
    site_id       = optional(string)
    site_secret   = optional(string)
    admin_email   = optional(string)

    log_level         = optional(string)
    cert_resolver     = optional(string)
    cors_origin       = optional(string)
    cors_credentials  = optional(bool)
    gerbil_start_port = optional(number)
    # pangolin_dashboard_url: "{{ pangolin_dashboard_url | default('') }}"
    # pangolin_base_domain: "{{ pangolin_base_domain | default('') }}"
    # pangolin_secret: "{{ pangolin_secret | default('') }}"
    # pangolin_admin_email: "{{ pangolin_admin_email | default('') }}"
    # theMP: "{{ mount_point | default('') }}"
    # this_host: "{{ ansible_facts['hostname'] | default('localhost') }}"
    # pangolin_deploy_user: "{{ pangolin_deploy_user | default(ansible_facts['env']['USER'] | default('root')) }}"
    # pangolin_log_level: "{{ pangolin_log_level | default('INFO') }}"
    # pangolin_cert_resolver: "{{ pangolin_cert_resolver | default('letsencrypt') }}"
    # pangolin_cors_origin: "{{ pangolin_cors_origin | default(pangolin_dashboard_url) }}"
    # pangolin_cors_credentials: "{{ pangolin_cors_credentials | default(true) }}"
    # pangolin_gerbil_start_port: "{{ pangolin_gerbil_start_port | default(51820) }}"

  })
  description = "Optional Pangolin settings for the VM."

  validation {
    condition     = !(coalesce(var.pangolin.enabled, false)) || (trimspace(coalesce(var.pangolin.site_id, "")) != "" && trimspace(coalesce(var.pangolin.site_secret, "")) != "")
    error_message = "pangolin.site_id and pangolin.site_secret are required when pangolin.enabled is true."
  }
}

locals {

  defaults = var.defaults

  aliases_default = [
    {
      name  = "dc"
      value = "docker compose"
    },
    {
      name  = "dcd"
      value = "dc down -v"
    },
    {
      name  = "dcu"
      value = "dc up -d"
    },
    {
      name  = "dcdu"
      value = "dcd; dcu"
    }
  ]

  aliases = coalesce(var.aliases, local.aliases_default)

  git = {
    commit     = try(module.git_info.commit, "unknown")
    remote_url = try(module.git_info.remote_url, "unknown")
    source     = try(module.git_info.source, "unknown")
    is_dirty   = try(module.git_info.is_dirty, "false")
  }

  ansible_default_run_order = 99999

  oci_defaults = {
    tenancy_ocid     = ""
    compartment_ocid = ""
    region           = ""
    user_ocid        = ""
    fingerprint      = ""
    private_key_path = "~/.ssh/id_ed25519"
  }

  stack_defaults = {
    prefix            = "darter"
    name              = var.instance_name
    domain_suffix     = "oraclevcn.com"
    vcn_dns_prefix    = "vcn"
    dns_prefix_subnet = "subnet"
  }

  network_defaults = {
    vcn_cidr_blocks   = ["10.0.0.0/16"]
    subnet_cidr_block = "10.0.80.0/24"
    ipv6_enabled      = true
  }

  instances = var.instances

  this_instance_lookup = local.instances[trimspace(coalesce(var.instance_name, ""))]

  this_instance = merge (
                          {
                            user            = "ubuntu"
                            password        = ""
                            password_hash   = ""
                            private_ip      = ""
                            ssh_public_port = 22
                            ssh_aliases     = []
                            shape           = "VM.Standard.E2.1.Micro"
                            shape_config    = null
                          },
                          local.this_instance_lookup
                        )

  ssh_defaults = {
    public_key_files       = ["~/.ssh/id_ed25519.pub"]
    public_port            = try(trimspace(local.this_instance.ssh_public_port), local.defaults.instance.ssh_public_port)
    ssh_allowed_ipv4_cidrs = ["0.0.0.0/0"]
    ssh_allowed_ipv6_cidrs = ["::/0"]
    ssh_log_level          = "INFO"
    ssh_aliases            = try(local.this_instance.ssh_aliases, local.defaults.instance.ssh_aliases)
    firewall_command       = "ufw"
    StrictHostKeyChecking  = "accept-new"
  }

  storage_defaults = {
    block_vol_mounts = []
  }


  cloudflared_defaults = {
    enabled      = false
    tunnel_token = ""
  }

  netbird_defaults = {
    enabled    = false
    setup_key  = ""
    extra_args = "--allow-server-ssh --enable-ssh-sftp --log-level info"
  }

  wireguard_defaults = {
    enabled = false
    # public_key = ""
  }

  ansible_defaults = {
    enabled = false
    # deploy_key_path = null
    repository = "https://github.com/itsalljustdata/ansible-playbooks.git"
    branch = "main"
    playbooks  = []
    run_individually = false
    # deploy_key      = null
  }

  packages_wg = local.wireguard.enabled ? ["wireguard-tools", "iptables"] : []

  packages_defaults = [
    "ansible-core",
    "apt-listchanges",
    "curl",
    "bind9-dnsutils",
    "fastfetch",
    "git",
    "htop",
    "iotop",
    "iputils-ping",
    "jq",
    "lsof",
    "nano",
    "ocfs2-tools",
    "python3-pip",
    "rsync",
    "tcpdump",
    "ufw",
    "unattended-upgrades",
    "vim-tiny",
    "wget"
  ]
  snaps_defaults = [
  ]


  snaps = concat(local.snaps_defaults, coalesce(var.snaps, []))
  
  ssh_localforwards_tmp = [
    for forward in try(var.ssh_localforwards, []) : merge(forward, {
      local_port = forward.local_port != null ? forward.local_port : forward.remote_port
      remote_host = (
        forward.remote_host != null &&
        strcontains(forward.remote_host, "::") &&
        !startswith(forward.remote_host, "[")
        ? "[${forward.remote_host}]"
        : forward.remote_host
      )
    })
  ]

  lh_v4_base = ["127.0.0.1", "localhost"]
  lh_v4   = concat(local.lh_v4_base, [local.public_IPv4])
  lh_v6   = concat(["[::1]", "[localhost]"], local.lh_v4_base, [local.public_IPv6])
  lh_both = concat(local.lh_v4, local.lh_v6)


  # {
  #   "both": [
  #     "127.0.0.1",
  #     "localhost",
  #     "152.67.97.218",
  #     "[::1]",
  #     "[localhost]",
  #     "127.0.0.1",
  #     "localhost",
  #     "2603:c022:400a:8600:0:b1f7:de8a:8e29"
  #   ],
  #   "v4": [
  #     "127.0.0.1",
  #     "localhost",
  #     "152.67.97.218"
  #   ],
  #   "v4_base": [
  #     "127.0.0.1",
  #     "localhost"
  #   ],
  #   "v6": [
  #     "[::1]",
  #     "[localhost]",
  #     "127.0.0.1",
  #     "localhost",
  #     "2603:c022:400a:8600:0:b1f7:de8a:8e29"
  #   ]
  # },

  ssh_localforwards_specified = [
    for forward in local.ssh_localforwards_tmp : forward
    if forward.remote_host != null && !contains(local.lh_both, forward.remote_host)
  ]

  ssh_localforwards_localhost_ipv4 = [
    for forward in local.ssh_localforwards_tmp : merge(forward, {
      remote_host = local.lh_v4[0]
    })
    if forward.remote_host == null || contains(local.lh_v4, forward.remote_host)
  ]

  ssh_localforwards_localhost_ipv6 = local.network.ipv6_enabled ? [
    for forward in local.ssh_localforwards_tmp : merge(forward, {
      remote_host = local.lh_v6[0]
    })
    if forward.remote_host == null
    || contains(local.lh_v6, forward.remote_host)
  ] : []

  ssh_localforwards = concat(
    local.ssh_localforwards_specified,
    local.ssh_localforwards_localhost_ipv4,
    local.ssh_localforwards_localhost_ipv6
  )


  ssh_localforwards_ipv4  = [for forward in local.ssh_localforwards : forward if contains(local.lh_v4, forward.remote_host)]
  ssh_localforwards_ipv6  = [for forward in local.ssh_localforwards : forward if contains(local.lh_v6, forward.remote_host) && strcontains(forward.remote_host, "[")]
  ssh_localforwards_other = [for forward in local.ssh_localforwards : forward if !contains(local.lh_both, forward.remote_host)]


  vm_defaults = {
    user               = try(trimspace(local.this_instance.user), "ubuntu")
    password           = try(trimspace(local.this_instance.password), "")
    password_hash      = try(trimspace(local.this_instance.password_hash), "")
    timezone           = "Australia/Perth"
    image_ocid         = ""
    vcn_ocid           = var.vcn_ocid
    shape              = try(trimspace(local.this_instance.shape), "VM.Standard.E2.1.Micro")
    shape_config       = try(local.this_instance.shape_config, null)
    create_reserved_ip = false
    private_ip         = try(trimspace(local.this_instance.private_ip), "")
  }


  mount_block_vols_playbook_name = var.mount_block_vols_playbook_name != "" ? trimspace(var.mount_block_vols_playbook_name) : ""
  ssh_config_playbook_name       = var.ssh_config_playbook_name != "" ? trimspace(var.ssh_config_playbook_name) : ""
  ansible_block_vol_playbook = (
    local.ansible_tmp.repository != null && length(local.storage.block_vol_mounts) > 0 && local.mount_block_vols_playbook_name != ""
    ? {
      name = local.mount_block_vols_playbook_name
      vars = [{
        key   = "mountpoints"
        value = [for mount in local.storage.block_vol_mounts : mount.path]
      }]
      run_order = 0
    }
    : null
  )

  ansible_ssh = (
    local.ansible_tmp.repository != null && local.ssh_config_playbook_name != "" ? {
      name = local.ssh_config_playbook_name
      vars = [
        {
          key   = "ssh_port"
          value = local.ssh.public_port
        },
        {
          key   = "ssh_user"
          value = local.vm.user
        },
        {
          key   = "ssh_authorized_keys"
          value = local.ssh_public_keys_content
        }
      ]
      run_order = 10
    }
    : null
  )

  oci         = merge(local.oci_defaults, { for k, v in try(var.oci, {}) : k => v if v != null })
  stack       = merge(local.stack_defaults, { for k, v in try(var.stack, {}) : k => v if v != null })
  network     = merge(local.network_defaults, { for k, v in try(var.network, {}) : k => v if v != null })
  ssh         = merge(local.ssh_defaults, { for k, v in try(var.ssh, {}) : k => v if v != null })
  storage_tmp = merge(local.storage_defaults, { for k, v in try(var.storage, {}) : k => v if v != null })
  cloudflared = merge(local.cloudflared_defaults, { for k, v in try(var.cloudflared, {}) : k => v if v != null })

  storage = merge(local.storage_tmp, {
    block_vol_mounts = [
      for mount in coalesce(local.storage_tmp.block_vol_mounts, []) :
      trimspace(mount.fs_type) == "ocfs2" ? merge(mount, {
        ocfs2 = merge(mount.ocfs2, {
          cluster_name = trimspace(try(mount.ocfs2.cluster_name, "")) != "" ? mount.ocfs2.cluster_name : local.stack.prefix
          cluster_peers = length(coalesce(try(mount.ocfs2.cluster_peers, null), [])) > 0 ? mount.ocfs2.cluster_peers : [
            for instance_name, instance in local.instances : {
              name = instance_name
              ip   = trimspace(try(instance.private_ip, ""))
            }
            if trimspace(try(instance.private_ip, "")) != ""
          ]
        })
      }) : mount
    ]
  })


  pangolin_default_url = "https://app.pangolin.net"
  pangolin = merge({
    enabled = false

    dashboard_url = local.pangolin_default_url
    base_domain   = local.stack.domain_suffix
    site_id       = "***UNDEFINED***"
    site_secret   = "***UNDEFINED***"
    admin_email   = "${local.vm.user}@${local.stack.domain_suffix}"

    log_level         = "info"
    cert_resolver     = "letsencrypt"
    cors_origin       = local.pangolin_default_url
    cors_credentials  = true
    gerbil_start_port = 51821
    },
    { for k, v in try(var.pangolin, {}) : k => v if v != null }
  )
  netbird                  = merge(local.netbird_defaults, { for k, v in try(var.netbird, {}) : k => v if v != null })
  wireguard                = merge(local.wireguard_defaults, { for k, v in try(var.wireguard, {}) : k => v if v != null })
  ansible_tmp              = merge(local.ansible_defaults, { for k, v in try(var.ansible, {}) : k => v if v != null })
  ansible_playbooks_config = try(local.ansible_tmp.playbooks, [])
  # do_read_key = local.ansible_tmp.deploy_key_path != null && trimspace(local.ansible_tmp.deploy_key_path) != ""

  ansible_default_playbooks = [
    {
      name = "prettify-json-folder.yml"
      vars = [
        { key = "json_folder",
          value = "/home/${local.vm.user}/cloud-init-playbooks"
        },
        { key = "recurse", value = true }
      ]
      run_order = 0
    },
    {
      name = "install-oci-cli.yml"
      vars      = []
      run_order = 5
    },
    {
      name = "ssh-firewall-ufw.yml"
      vars = [
        {
          key = "extra_ssh_port", 
          # Pass the SSH public port to the playbook
          # The playbook opens this port and 22 by default.
          # If we pass 22, then playbook will handle it accordingly.
          value = local.ssh.public_port
        },
        {
          key = "subnet_cidr_block"
          value = local.network.subnet_cidr_block
        }

      ]
      run_order = 10
    },
    {
      name      = "docker.yml"
      vars      = []
      run_order = 20
    },
    {
      name = "docker-locations.yml"
      vars = [
        { key = "mount_point", value = local.block_mounts[0].path }
      ]
      run_order = 21
    },
    {
      name      = "zsh.yml"
      vars      = [
        { key = "ansible_user", value = local.vm.user }
      ]
      run_order = 30
    },
    {
      name = "configure-locale.yml"
      vars = [
        { key = "system_locale", value = var.locale }
      ]
      run_order = 40
    },
    {
      name = "create-mount-symlinks.yml"
      vars = [
        { key = "mount_point", value = local.block_mounts[0].path },
        { key = "vm_username", value = local.vm.user }
      ]
      run_order = 50
    }
    # {
    #   name = "prettify-json-folders.yml"
    #   vars = [
    #     { key = "json_folders",
    #       value = [
    #               # "${local.block_mounts[0].path}/compose",
    #                "/home/${local.vm.user}/cloud-init-playbooks"
    #               ]
    #     },
    #     { key = "recurse", value = false }
    #   ]
    #   run_order = 60
    # }


  ]


  ansible_cloudflared = (
    local.ansible_tmp.enabled &&
    local.cloudflared.enabled
    ? {
      name = "cloudflared.yml"
      vars = [
        { key = "tunnel_token", value = local.cloudflared.tunnel_token }
      ]
      run_order = local.ansible_default_run_order
    }
    : null
  )

  ansible_netbird = (
    local.ansible_tmp.enabled &&
    local.netbird.enabled
    ? {
      name = "netbird.yml"
      vars = [
        { key = "netbird_setup_key", value = local.netbird.setup_key },
        { key = "netbird_extra_args", value = local.netbird.extra_args },
        { key = "netbird_profile_name", value = local.stack.prefix },
        { key = "netbird_owner", value = local.vm.user }
      ]
      run_order = 100
    }
    : null
  )

  ansible_pangolin = (
    local.ansible_tmp.enabled &&
    local.pangolin.enabled
    ? {
      name = "pangolin.yml"
      vars = [
        { key = "pangolin_site_id", value = local.pangolin.site_id },
        { key = "pangolin_site_secret", value = local.pangolin.site_secret },
        { key = "pangolin_dashboard_url", value = local.pangolin.dashboard_url },
        # { key = "pangolin_base_domain", value = local.pangolin.base_domain },
        # { key = "pangolin_admin_email", value = local.pangolin.admin_email },
        # { key = "pangolin_log_level", value = local.pangolin.log_level },
        # { key = "pangolin_cert_resolver", value = local.pangolin.cert_resolver },
        # { key = "pangolin_cors_origin", value = local.pangolin.cors_origin },
        # { key = "pangolin_cors_credentials", value = local.pangolin.cors_credentials },
        # { key = "pangolin_gerbil_start_port", value = local.pangolin.gerbil_start_port },
        { key = "pangolin_deploy_user", value = local.vm.user },
        { key = "theMP", value = try(local.block_mounts[0].path, "") }
      ]
      run_order = local.ansible_default_run_order
    }
    : null
  )

  ansible_playbooks_conditional = concat(
    local.ansible_block_vol_playbook != null ? [local.ansible_block_vol_playbook] : [],
    local.ansible_ssh != null ? [local.ansible_ssh] : [],
    local.ansible_cloudflared != null ? [local.ansible_cloudflared] : [],
    local.ansible_pangolin != null ? [local.ansible_pangolin] : [],
    local.ansible_netbird != null ? [local.ansible_netbird] : []
  )


  ansible_playbooks = concat(
    try(local.ansible_playbooks_conditional, []),
    try(local.ansible_default_playbooks, []),
    try(local.ansible_tmp.playbooks, [])
  )

  playbooks = [
    for pb in local.ansible_playbooks : {
      name      = trimspace(coalesce(pb.name, ""))
      vars      = try(pb.vars, [])
      run_order = try(pb.run_order, null) == null ? local.ansible_default_run_order : pb.run_order
    }
  ]

  playbooks2_by_sort_key = {
    for index, pb in local.playbooks :
    format("%010d:%s:%06d", pb.run_order, pb.name, index) => pb
  }

  playbooks2 = [
    for sort_key in sort(keys(local.playbooks2_by_sort_key)) :
    local.playbooks2_by_sort_key[sort_key]
  ]

  ansible = merge(local.ansible_tmp, {
    repository = local.ansible_tmp.repository != null ? trimspace(local.ansible_tmp.repository) : null
    branch = trimspace(coalesce(local.ansible_tmp.branch, "main")) != "" ? trimspace(local.ansible_tmp.branch) : "main"
    playbooks  = local.playbooks2
    # deploy_key = local.do_read_key ? trimspace(file(pathexpand(local.ansible_tmp.deploy_key_path))) : null
  })

  ansible_repo_hostname = (
    local.ansible.repository != null &&
    startswith(local.ansible.repository, "git@")
    ? try(regex("^git@([^:]+):", local.ansible.repository)[0], null)
    : null
  )

  ansible_repo_name = local.ansible.repository != null ? trimsuffix(
    split("/", (
      can(regex("^[^@]+@[^:]+:(.+)$", local.ansible.repository))
      ? regex("^[^@]+@[^:]+:(.+)$", local.ansible.repository)[0]
      : can(regex("^.+://[^/]+/(.+)$", local.ansible.repository))
        ? regex("^.+://[^/]+/(.+)$", local.ansible.repository)[0]
        : local.ansible.repository
    ))[length(split("/", (
      can(regex("^[^@]+@[^:]+:(.+)$", local.ansible.repository))
      ? regex("^[^@]+@[^:]+:(.+)$", local.ansible.repository)[0]
      : can(regex("^.+://[^/]+/(.+)$", local.ansible.repository))
        ? regex("^.+://[^/]+/(.+)$", local.ansible.repository)[0]
        : local.ansible.repository
    ))) - 1],
    ".git"
  ) : "ansible-repo"

  vm_tmp = merge(local.vm_defaults, { for k, v in try(var.vm, {}) : k => v if v != null })

  imageKeys = [
    "id", "display_name",
    "operating_system", "operating_system_version",
    "time_created"
  ]

  images_all = [
    for source_image in data.oci_core_images.all.images : {
      for key in local.imageKeys : key => source_image[key]
      if can(source_image[key])
    }
  ]

  versions_all = flatten([
    for operating_system in sort(distinct([
      for image in local.images_all : image.operating_system
      ])) : [
      for operating_system_version in reverse(sort(distinct([
        for image in local.images_all : image.operating_system_version
        if image.operating_system == operating_system
        ]))) : {
        operating_system         = operating_system
        operating_system_version = operating_system_version
      }
    ]]
  )

  ubuntu_images_all = [
    for image in local.images_all : image
    if image.operating_system == "Canonical Ubuntu"
  ]
  # version
  versions_ubuntu_all = reverse(sort(distinct([
    for image in local.ubuntu_images_all :
    tonumber(split(" ", image.operating_system_version)[0])
  ])))

  ubuntu_images_minimal_all = [
    for image in local.ubuntu_images_all : image
    if strcontains(image.operating_system_version, "Minimal")
  ]
  versions_ubuntu_minimal = reverse(sort(distinct([
    for image in local.ubuntu_images_minimal_all :
    tonumber(split(" ", image.operating_system_version)[0])
  ])))

  latest_version_ubuntu = local.versions_ubuntu_minimal[0]

  # the most recent version of each Ubuntu operating system version
  ubuntu_images_minimal_by_version = flatten([
    for version in local.versions_ubuntu_minimal : slice([
      for image in local.ubuntu_images_minimal_all : image
      if startswith(image.operating_system_version, tostring(version))
    ], 0, 1)
  ])

  # oracle_images = [
  #   for image in local.images_all : image
  #   if image.operating_system == "Oracle Linux" &&
  #   image.operating_system_version == "10"
  # ]

  image_default = [
    for image in local.ubuntu_images_minimal_by_version : image
    if startswith(image.operating_system_version, tostring(local.latest_version_ubuntu))
  ][0]

  vm = merge(local.vm_tmp, {
    image_ocid = trimspace(local.vm_tmp.image_ocid) != "" ? local.vm_tmp.image_ocid : try(
      local.image_default.id,
      ""
    )
  })

  packages = sort(distinct(concat(local.packages_defaults, local.packages_wg, try(var.packages, []))))

  stack_name    = local.stack.name != "" ? local.stack.name : "${local.stack.prefix}"
  this_vm_name  = local.stack.name != "" ? local.stack.name : "vm-${local.stack.prefix}"
  this_lb_name  = "net-lb-${local.stack.prefix}"
  this_vcn_name = "net-${local.stack.vcn_dns_prefix == "net" ? "" : "${local.stack.vcn_dns_prefix}-"}${local.stack.prefix}"

  dns = {
    vcn_label     = "${local.stack.vcn_dns_prefix}${local.stack.prefix}"
    subnet_label  = "${local.stack.dns_prefix_subnet}${local.stack.prefix}"
    search_domain = "${local.stack.vcn_dns_prefix}${local.stack.prefix}.${local.stack.domain_suffix}"
    public_name   = "${local.stack.prefix}.${local.stack.domain_suffix}"
  }

  ssh_public_keys_content = [
    for public_key_file in local.ssh.public_key_files :
    trimspace(file(pathexpand(public_key_file)))
  ]

  public_IPv4 = local.vm.create_reserved_ip ? try(oci_core_public_ip.vm_reserved_ip[0].ip_address, oci_core_instance.compute_instance.public_ip) : oci_core_instance.compute_instance.public_ip
  public_IPv6 = local.network.ipv6_enabled ? try(
    oci_core_instance.compute_instance.create_vnic_details[0].ipv6address_ipv6subnet_cidr_pair_details[0].ipv6address,
    ""
  ) : ""
  public_IP        = local.public_IPv6 != "" ? local.public_IPv6 : local.public_IPv4
  ssh_aliases      = concat([local.this_vm_name], coalesce(local.ssh.ssh_aliases, []))
  ssh_aliases_ipv6 = [for alias in local.ssh_aliases : "${alias}6"]

  resource_names = {
    compartment      = "cmp-${local.stack.prefix}"
    vm_instance      = local.this_vm_name
    hostname_label   = null
    primary_vnic     = "vnic-${local.this_vm_name}"
    vm_ip            = "${local.this_vm_name}-public-ip"
    internet_gateway = "net-gw-${local.this_vcn_name}"
    nat_gateway      = "net-nat-${local.this_vcn_name}"
    nat_gateway_ip   = "${local.this_vcn_name}-nat-gw-ip"
    nlb              = local.this_lb_name
    nlb_ip           = "${local.this_lb_name}-public-ip"
    listener         = "${local.this_lb_name}-${local.this_vm_name}-listener-ssh"
    backend_set      = "${local.this_lb_name}-${local.this_vm_name}-backend-set-ssh"
    vcn              = local.this_vcn_name
    subnet           = "${local.this_vcn_name}-subnet"
    dhcp_options     = "${local.this_vcn_name}-dhcp"
    route_table      = "${local.this_vcn_name}-route"
    security_list    = "${local.this_vcn_name}-sec"
  }

  stack_compartment_found = length(data.oci_identity_compartments.stack_compartment_lookup.compartments) > 0
  stack_compartment_id    = local.stack_compartment_found ? data.oci_identity_compartments.stack_compartment_lookup.compartments[0].id : ""
  explicit_compartment_id = local.oci.compartment_ocid != null && local.oci.compartment_ocid != "" ? local.oci.compartment_ocid : ""

  compartment_id = length(oci_identity_compartment.stack_compartment) > 0 ? oci_identity_compartment.stack_compartment[0].id : (
    local.stack_compartment_id != "" ? local.stack_compartment_id : (
      local.explicit_compartment_id != "" ? local.explicit_compartment_id : local.oci.tenancy_ocid
    )
  )


  image = try(
    one([
      for source_image in local.images_all : source_image
      if source_image.id == local.vm.image_ocid
    ]),
    null
  )

  # block_vol_fields = ["display_name","size_in_gbs","size_in_mbs"]

  block_vol_defaults = {
    is_shareable  = true
  }

  block_mount_volumes = {
    for ocid, volume in data.oci_core_volume.block_mount_volumes :
    ocid => volume
  }

  block_mounts = [
    for mount in local.storage.block_vol_mounts :
    merge(local.block_vol_defaults, mount, local.block_mount_volumes[mount.ocid])
  ]
  # block_mount_volume_names = {
  #   for ocid, volume in local.block_mount_volumes :
  #   ocid => volume.display_name
  # }

  # block_mounts = []

}
