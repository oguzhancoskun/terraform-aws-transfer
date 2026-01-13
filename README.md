# terraform-aws-transfer

Terraform module for managing AWS Transfer Family SFTP users with flexible IAM role assignment and S3 access controls.

## Features

- Create and manage Transfer Family users with SSH key authentication
- Flexible IAM role assignment: use existing roles, auto-create roles, or fall back to a default
- Permission presets (read, write, read_write, full, admin) for simplified S3 access control
- Group templates for common access patterns (vendor_upload, client_download, etc.)
- Quick user setup with minimal configuration
- Enable/disable users without removing them
- Support for logical home directories with custom directory mappings
- SSH keys stored securely in AWS SSM Parameter Store
- Group-based user organization with shared configurations
- Connection info output for easy onboarding

## Prerequisites

- Existing AWS Transfer Family server
- S3 bucket(s) for SFTP storage
- SSH public keys stored in SSM Parameter Store
- Default IAM role (optional, for groups without explicit role configuration)

## Quick Start

```hcl
module "transfer_users" {
  source = "path/to/terraform-aws-transfer"

  transfer_server_id = "s-1234567890abcdef0"

  # Use predefined templates
  user_groups = {
    vendors  = { base_target = "/my-bucket/vendors", template = "vendor_upload" }
    clients  = { base_target = "/my-bucket/clients", template = "client_download" }
    partners = { base_target = "/my-bucket/partners", template = "partner_full" }
  }

  # Minimal user setup - permissions inherited from group template
  quick_users = {
    vendor1  = { group = "vendors" }
    client1  = { group = "clients" }
    partner1 = { group = "partners" }
  }
}
```

## Usage

### Standard Configuration

```hcl
module "transfer_users" {
  source = "path/to/terraform-aws-transfer"

  transfer_server_id     = "s-1234567890abcdef0"
  default_sftp_role_name = "sftp_default_role"

  user_groups = {
    # Use existing IAM role
    finance = {
      base_target = "/my-bucket/finance"
      role_arn    = "arn:aws:iam::123456789012:role/sftp_finance_role"
    }

    # Auto-create IAM role with custom policy
    vendors = {
      base_target = "/my-bucket/vendors"
      create_role = true
      policy = {
        bucket_arns     = ["arn:aws:s3:::my-bucket"]
        allowed_actions = ["s3:GetObject", "s3:PutObject"]
        path_prefix     = "vendors/*"
      }
    }
  }

  transfer_users = {
    alice = {
      group       = "finance"
      permissions = "read_write"
    }

    bob = {
      group            = "vendors"
      permissions      = "full"
      ssm_ssh_key_path = "/custom/path/bob-key"
    }

    # Disable user without removing
    old_user = {
      group   = "vendors"
      enabled = false
    }
  }
}
```

## Group Templates

Predefined templates for common access patterns:

| Template | Permission | Use Case |
|----------|------------|----------|
| `vendor_upload` | write | Vendors uploading files only |
| `vendor_exchange` | read_write | Vendors uploading and downloading |
| `client_download` | read | Clients downloading files only |
| `partner_full` | full | Partners with full access |
| `internal_admin` | admin | Internal users with admin access |

## Permission Presets

| Preset | S3 Actions |
|--------|------------|
| `read` | GetObject, GetObjectVersion |
| `write` | PutObject |
| `read_write` | GetObject, GetObjectVersion, PutObject |
| `full` | GetObject, GetObjectVersion, PutObject, DeleteObject |
| `admin` | All above + GetObjectAcl, PutObjectAcl |

## Storing SSH Keys

Before applying, store SSH public keys in SSM Parameter Store:

```bash
# Default path: /sftp/ssh-keys/{username}
aws ssm put-parameter \
  --name "/sftp/ssh-keys/alice" \
  --value "ssh-rsa AAAAB3NzaC1yc2E..." \
  --type SecureString

# Custom path (specify in user config)
aws ssm put-parameter \
  --name "/custom/path/bob-key" \
  --value "ssh-rsa AAAAB3NzaC1yc2E..." \
  --type SecureString
```

## Examples

- [Simple example](examples/simple) - Quick setup using templates and quick_users
- [Complete example](examples/complete) - Multiple groups with different role configurations

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| terraform | >= 1.0 |
| aws | >= 5.0 |

## Providers

| Name | Version |
|------|---------|
| aws | >= 5.0 |

## Resources

| Name | Type |
|------|------|
| [aws_iam_role.group_role](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.group_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_transfer_ssh_key.user_ssh_key](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/transfer_ssh_key) | resource |
| [aws_transfer_user.transfer_user](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/transfer_user) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| transfer_server_id | The ID of the AWS Transfer Family server | `string` | n/a | yes |
| default_sftp_role_name | Default IAM role name for SFTP users | `string` | `"_sftp_transferfamily_role"` | no |
| ssm_key_prefix | Default SSM Parameter Store prefix for SSH keys | `string` | `"/sftp/ssh-keys"` | no |
| role_name_prefix | Prefix for auto-created IAM role names | `string` | `"sftp"` | no |
| tags | Tags to apply to created resources | `map(string)` | See variables file | no |
| permission_presets | Predefined S3 permission sets | `map(list(string))` | See variables file | no |
| group_templates | Predefined group templates for common patterns | `map(string)` | See variables file | no |
| user_groups | Group configurations with base_target and role options | `map(object)` | `{}` | no |
| transfer_users | Full user configuration with all options | `map(object)` | `{}` | no |
| quick_users | Simplified user creation (username + group) | `map(object)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| transfer_user_arns | Map of Transfer Family user ARNs |
| created_role_arns | Map of IAM role ARNs created for groups |
| user_names | List of created Transfer Family usernames |
| users_by_group | Map of users organized by their group |
| server_endpoint | Transfer Family server endpoint |
| connection_info | Connection information for each user |
<!-- END_TF_DOCS -->

## Group Configuration Options

Groups support three IAM role assignment methods:

1. **Template** (simplest): Set `template` to use predefined access pattern
2. **Existing role**: Set `role_arn` to use a pre-existing IAM role
3. **Auto-create role**: Set `create_role = true` with a `policy` block
4. **Default role**: Omit all to use `default_sftp_role_name`

## User Configuration Options

Two ways to create users:

1. **quick_users** (simplest): Just username and group, permissions inherited from template
2. **transfer_users** (full control): All options including custom directory mappings

## Roadmap

Future features planned for this module:

- [ ] **Transfer Server Creation** - Create and configure AWS Transfer Family servers (SFTP/FTPS/FTP protocols, VPC endpoints, custom hostnames)
- [ ] **S3 Bucket Management** - Provision S3 buckets with proper lifecycle policies, versioning, and encryption for SFTP storage
- [ ] **IAM Role Templates** - Pre-built IAM role templates for common access patterns
- [ ] **CloudWatch Logging** - Structured logging configuration for Transfer Family servers
- [ ] **Custom Identity Provider** - Support for API Gateway-based custom authentication
- [ ] **Multi-protocol Support** - AS2 protocol configuration for B2B file transfers
- [ ] **Secrets Manager Integration** - Alternative to SSM for SSH key storage
- [ ] **User Lifecycle Management** - Automated key rotation and user deprovisioning
- [ ] **Bulk User Import** - CSV/JSON import for large user sets

## Contributing

Contributions are welcome! Here's how you can help:

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/server-creation`)
3. Commit your changes (`git commit -am 'Add Transfer server creation'`)
4. Push to the branch (`git push origin feature/server-creation`)
5. Open a Pull Request

### Development Setup

```bash
# Format code
terraform fmt -recursive

# Validate
terraform validate

# Generate docs (requires terraform-docs)
terraform-docs markdown . > README.md
```

### Priority Contributions Needed

- Transfer server resource with VPC endpoint support
- S3 bucket module with SFTP-optimized defaults
- Examples for multi-account deployments
- Terratest integration tests
- GitHub Actions CI/CD pipeline

## Authors

Module managed by contributors.

## License

Apache 2.0 - See [LICENSE](LICENSE) for details.
