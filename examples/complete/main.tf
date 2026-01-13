# Complete example demonstrating AWS Transfer Family user management
# This example shows multiple user groups with different permission models

terraform {
  required_version = ">= 1.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# Prerequisites: Transfer server and S3 bucket should already exist
# Store SSH public keys in SSM Parameter Store before running this module

# Example: Store SSH key in SSM (run this first or use AWS Console)
# aws ssm put-parameter --name "/sftp/ssh-keys/alice" --value "ssh-rsa AAAA..." --type SecureString

module "transfer_users" {
  source = "../../"

  transfer_server_id     = "s-1234567890abcdef0" # Your existing Transfer server ID
  default_sftp_role_name = "sftp_default_role"   # Fallback IAM role

  # Define user groups with different access patterns
  user_groups = {
    # Group using an existing IAM role
    finance = {
      base_target = "/my-sftp-bucket/finance"
      role_arn    = "arn:aws:iam::123456789012:role/sftp_finance_role"
    }

    # Group with auto-created IAM role and custom policy
    vendors = {
      base_target = "/my-sftp-bucket/vendors"
      create_role = true
      policy = {
        bucket_arns     = ["arn:aws:s3:::my-sftp-bucket"]
        allowed_actions = ["s3:GetObject", "s3:PutObject"]
        path_prefix     = "vendors/*"
      }
    }

    # Group using the default role (no role_arn specified)
    contractors = {
      base_target = "/my-sftp-bucket/contractors"
    }
  }

  # Define individual users
  transfer_users = {
    alice = {
      group       = "finance"
      permissions = "read_write"
      # Uses default SSM path: /sftp/ssh-keys/alice
    }

    bob = {
      group            = "vendors"
      permissions      = "full"
      ssm_ssh_key_path = "/custom/path/bob-ssh-key" # Custom SSM path
    }

    charlie = {
      group               = "contractors"
      permissions         = "read"
      home_directory_type = "LOGICAL"
      # Custom directory mappings for advanced use cases
      custom_directory_mappings = [
        {
          entry  = "/uploads"
          target = "/my-sftp-bucket/contractors/charlie/uploads"
        },
        {
          entry  = "/downloads"
          target = "/my-sftp-bucket/contractors/charlie/downloads"
        }
      ]
    }
  }
}

output "user_arns" {
  value = module.transfer_users.transfer_user_arns
}

output "created_roles" {
  value = module.transfer_users.created_role_arns
}
