# Simple example - Minimal setup using quick_users and templates
# Best for getting started quickly with common patterns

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

module "transfer_users" {
  source = "../../"

  transfer_server_id = "s-1234567890abcdef0"

  # Use predefined templates for common patterns
  user_groups = {
    vendors = {
      base_target = "/my-bucket/vendors"
      template    = "vendor_upload" # Write-only access
    }

    clients = {
      base_target = "/my-bucket/clients"
      template    = "client_download" # Read-only access
    }

    partners = {
      base_target = "/my-bucket/partners"
      template    = "partner_full" # Full access
    }
  }

  # Quick user setup - minimal configuration
  # Permissions inherited from group template
  quick_users = {
    vendor1  = { group = "vendors" }
    vendor2  = { group = "vendors" }
    client1  = { group = "clients" }
    partner1 = { group = "partners" }

    # Override template permission for specific user
    vendor_admin = { group = "vendors", permissions = "full" }

    # Temporarily disable a user without removing
    old_vendor = { group = "vendors", enabled = false }
  }
}

output "connection_commands" {
  value = module.transfer_users.connection_info
}
