# Terraform OCI Docker VM

Terraform configuration for provisioning an Oracle Cloud Infrastructure VM, cloud-init files, Ansible setup, networking, and optional block-volume mounts.

## Requirements

- Terraform >= 1.5
- OCI credentials and private API key
- An OCI compartment/tenancy with permission to create the required resources
- A public SSH key for the VM user
- Optional: Ansible playbook repository with a NetBird setup key, Cloudflared tunnel token, or other secrets

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init
terraform fmt
terraform validate
terraform plan
terraform apply
```

Keep `terraform.tfvars` and `terraform.tfstate*` out of source control. They can contain credentials and setup secrets.

## Configuration

Main configuration is grouped in `terraform.tfvars`:

- `oci`: tenancy, compartment, region, API user, fingerprint, and private-key path
- `stack`: names, prefixes, and domain labels
- `network`: VCN and subnet CIDRs
- `ssh`: public keys, allowed CIDRs, SSH port, aliases, and firewall command
- `vm`: login user, password/hash, timezone, image, shape, and reserved IP
- `storage`: OCI block volumes and mount configuration
- `ansible`: repository, deploy key, and playbooks with extra vars
- `docker`, `cloudflared`, `netbird`, `warp`, `pangolin`, `wireguard`: optional feature settings

## Apply Script

PowerShell wrapper:

```powershell
.\tf_apply.ps1
.\tf_apply.ps1 apply
.\tf_apply.ps1 preserve
.\tf_apply.ps1 destroy
```

The script writes stdout/stderr to separate logs in `terraform.stdout.log` and `terraform.stderr.log`.

## Outputs

Useful outputs are defined in `outputs.tf` and generated locally by `outputs.ps1`.

Cloud-init and generated VM files are written beneath `output/<vm-name>/`.

## Ansible Integration

The generated cloud-init configuration can clone `ansible.repository` and run playbooks in the `ansible.playbooks` list. Per-playbook extra vars are written to JSON files under `/home/<user>/cloud-init-playbooks/`.

Run playbooks manually after boot:

```bash
sudo runuser -u badger -- /bin/bash /home/badger/cloud-init-playbooks/cloud-init-playbooks.sh
```

## Security

- Do not commit `terraform.tfvars`, state files, private keys, password hashes, setup keys, or tunnel tokens.
- Use OCI compartment-level permissions and least privilege.
- Restrict public SSH CIDRs whenever possible.
- Review generated cloud-init before applying when sensitive values are involved.
