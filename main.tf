data "aws_transfer_server" "transfer_server" {
  server_id = var.transfer_server_id
}

# Default shared IAM role - used when group doesn't specify a role
data "aws_iam_role" "default_sftp_role" {
  count = length([for g in var.user_groups : g if g.role_arn == null && g.create_role != true]) > 0 ? 1 : 0
  name  = var.default_sftp_role_name
}

#------------------------------------------------------------------------------
# Merge quick_users into transfer_users for unified processing
#------------------------------------------------------------------------------

locals {
  # Resolve template permissions for groups
  group_default_permissions = {
    for name, group in var.user_groups : name => (
      group.template != null ? var.group_templates[group.template] : "read_write"
    )
  }

  # Convert quick_users to full user format and merge with transfer_users
  quick_users_expanded = {
    for username, user in var.quick_users : username => {
      group                     = user.group
      permissions               = coalesce(user.permissions, local.group_default_permissions[user.group])
      ssm_ssh_key_path          = null
      home_directory_type       = "LOGICAL"
      enabled                   = user.enabled
      custom_directory_mappings = null
    }
  }

  # Merge both user sources, transfer_users takes precedence
  all_users = merge(local.quick_users_expanded, var.transfer_users)

  # Filter to only enabled users
  enabled_users = {
    for username, user in local.all_users : username => user
    if lookup(user, "enabled", true) == true
  }
}

# Fetch SSH keys from SSM Parameter Store
data "aws_ssm_parameter" "ssh_keys" {
  for_each = local.enabled_users
  name     = coalesce(each.value.ssm_ssh_key_path, "${var.ssm_key_prefix}/${each.key}")
}

#------------------------------------------------------------------------------
# IAM Role Creation for groups with create_role = true
#------------------------------------------------------------------------------

# Trust policy for Transfer Family
data "aws_iam_policy_document" "transfer_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["transfer.amazonaws.com"]
    }
  }
}

# Filter groups that need role creation
locals {
  groups_needing_roles = {
    for name, group in var.user_groups : name => group
    if group.create_role == true && group.policy != null
  }
}

# Create IAM roles for groups
resource "aws_iam_role" "group_role" {
  for_each = local.groups_needing_roles

  name               = "${var.role_name_prefix}_${each.key}_role"
  assume_role_policy = data.aws_iam_policy_document.transfer_assume_role.json

  tags = merge(var.tags, {
    Group = each.key
  })
}

# Create IAM policies for groups
resource "aws_iam_role_policy" "group_policy" {
  for_each = local.groups_needing_roles

  name = "${var.role_name_prefix}_${each.key}_policy"
  role = aws_iam_role.group_role[each.key].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "AllowListBucket"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = each.value.policy.bucket_arns
        Condition = {
          StringLike = {
            "s3:prefix" = [each.value.policy.path_prefix]
          }
        }
      },
      {
        Sid      = "AllowObjectAccess"
        Effect   = "Allow"
        Action   = each.value.policy.allowed_actions
        Resource = [for arn in each.value.policy.bucket_arns : "${arn}/${each.value.policy.path_prefix}"]
      }
    ]
  })
}

#------------------------------------------------------------------------------
# User Configuration
#------------------------------------------------------------------------------

locals {
  # Resolve role ARN for each group
  group_role_arns = {
    for name, group in var.user_groups : name => (
      group.create_role == true && group.policy != null
      ? aws_iam_role.group_role[name].arn
      : group.role_arn != null
      ? group.role_arn
      : try(data.aws_iam_role.default_sftp_role[0].arn, null)
    )
  }

  users_config = {
    for username, user in local.enabled_users : username => {
      role_arn            = local.group_role_arns[user.group]
      home_directory_type = user.home_directory_type
      ssh_public_key      = data.aws_ssm_parameter.ssh_keys[username].value
      permissions         = user.permissions
      base_target         = var.user_groups[user.group].base_target
      home_directory_mappings = user.custom_directory_mappings != null ? user.custom_directory_mappings : [
        {
          entry  = "/"
          target = var.user_groups[user.group].base_target
        }
      ]
    }
  }

  # Parse bucket name and path from base_target (format: /bucket-name/path)
  user_bucket_paths = {
    for username, config in local.users_config : username => {
      bucket = split("/", trimprefix(config.base_target, "/"))[0]
      path   = join("/", slice(split("/", trimprefix(config.base_target, "/")), 1, length(split("/", trimprefix(config.base_target, "/")))))
    }
  }

  # Generate session policy for each user
  # For LOGICAL home directory - policy scoped to exact base_target path
  user_policies = {
    for username, config in local.users_config : username => jsonencode({
      Version = "2012-10-17"
      Statement = [
        {
          Sid      = "AllowListingOfUserFolder"
          Effect   = "Allow"
          Action   = ["s3:ListBucket"]
          Resource = ["arn:aws:s3:::${local.user_bucket_paths[username].bucket}"]
          Condition = {
            StringLike = {
              "s3:prefix" = local.user_bucket_paths[username].path != "" ? [
                "${local.user_bucket_paths[username].path}/*",
                "${local.user_bucket_paths[username].path}"
                ] : [
                "*"
              ]
            }
          }
        },
        {
          Sid      = "HomeDirObjectAccess"
          Effect   = "Allow"
          Action   = var.permission_presets[config.permissions]
          Resource = [local.user_bucket_paths[username].path != "" ? "arn:aws:s3:::${local.user_bucket_paths[username].bucket}/${local.user_bucket_paths[username].path}/*" : "arn:aws:s3:::${local.user_bucket_paths[username].bucket}/*"]
        }
      ]
    })
  }
}

#------------------------------------------------------------------------------
# Transfer Family Resources
#------------------------------------------------------------------------------

resource "aws_transfer_user" "transfer_user" {
  for_each = local.users_config

  server_id           = data.aws_transfer_server.transfer_server.id
  user_name           = each.key
  role                = each.value.role_arn
  home_directory_type = each.value.home_directory_type
  policy              = local.user_policies[each.key]

  dynamic "home_directory_mappings" {
    for_each = each.value.home_directory_mappings
    content {
      entry  = home_directory_mappings.value.entry
      target = home_directory_mappings.value.target
    }
  }
}

resource "aws_transfer_ssh_key" "user_ssh_key" {
  for_each = local.users_config

  server_id = data.aws_transfer_server.transfer_server.id
  user_name = aws_transfer_user.transfer_user[each.key].user_name
  body      = each.value.ssh_public_key
}
