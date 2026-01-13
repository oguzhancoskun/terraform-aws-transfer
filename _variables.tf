variable "transfer_server_id" {
  description = "The ID of the AWS Transfer Family server."
  type        = string
}

variable "default_sftp_role_name" {
  description = "Default IAM role name for SFTP users (used when group doesn't specify a role)"
  type        = string
  default     = "_sftp_transferfamily_role"
}

variable "tags" {
  description = "Tags to apply to created resources"
  type        = map(string)
  default = {
    ManagedBy = "terraform"
    Purpose   = "sftp-transfer-family"
  }
}

variable "ssm_key_prefix" {
  description = "Default SSM Parameter Store prefix for SSH keys"
  type        = string
  default     = "/sftp/ssh-keys"
}

variable "role_name_prefix" {
  description = "Prefix for auto-created IAM role names"
  type        = string
  default     = "sftp"
}

variable "permission_presets" {
  description = "Predefined S3 permission sets for SFTP users"
  type        = map(list(string))
  default = {
    "read" = [
      "s3:GetObject",
      "s3:GetObjectVersion"
    ]
    "write" = [
      "s3:PutObject"
    ]
    "read_write" = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:PutObject"
    ]
    "full" = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:PutObject",
      "s3:DeleteObject"
    ]
    "admin" = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:GetObjectAcl",
      "s3:PutObjectAcl"
    ]
  }
}

#------------------------------------------------------------------------------
# Predefined Group Templates - Easy setup for common patterns
#------------------------------------------------------------------------------

variable "group_templates" {
  description = "Predefined group templates for common access patterns"
  type        = map(string)
  default = {
    "vendor_upload"   = "write"      # Vendors can only upload files
    "vendor_exchange" = "read_write" # Vendors can upload and download
    "client_download" = "read"       # Clients can only download
    "partner_full"    = "full"       # Partners have full access
    "internal_admin"  = "admin"      # Internal users with admin access
  }
}

variable "user_groups" {
  description = "Group configurations - use existing role OR create new one"
  type = map(object({
    base_target = string
    # Option 1: Use existing role
    role_arn = optional(string)
    # Option 2: Create new role with custom policy
    create_role = optional(bool, false)
    policy = optional(object({
      bucket_arns     = list(string)          # e.g., ["arn:aws:s3:::my-bucket"]
      allowed_actions = list(string)          # e.g., ["s3:GetObject", "s3:PutObject"]
      path_prefix     = optional(string, "*") # e.g., "finance/*" or "*"
    }))
    # Option 3: Use predefined template (simplest)
    template = optional(string) # e.g., "vendor_upload", "client_download"
  }))
  default = {}

  validation {
    condition = alltrue([
      for name, group in var.user_groups : !(group.role_arn != null && group.create_role == true)
    ])
    error_message = "Cannot specify both role_arn and create_role=true for the same group."
  }
}

variable "transfer_users" {
  description = "Map of Transfer Family users"
  type = map(object({
    group               = string
    permissions         = optional(string, "read_write")
    ssm_ssh_key_path    = optional(string)
    home_directory_type = optional(string, "LOGICAL")
    enabled             = optional(bool, true) # Easy enable/disable without removing
    custom_directory_mappings = optional(list(object({
      entry  = string
      target = string
    })))
  }))
  default = {}

  validation {
    condition = alltrue([
      for user in values(var.transfer_users) : contains(["read", "write", "read_write", "full", "admin"], user.permissions)
    ])
    error_message = "User permissions must be one of: read, write, read_write, full, admin."
  }

  validation {
    condition = alltrue([
      for user in values(var.transfer_users) : contains(["LOGICAL", "PATH"], user.home_directory_type)
    ])
    error_message = "Home directory type must be either LOGICAL or PATH."
  }
}

#------------------------------------------------------------------------------
# Quick User Setup - Simplified user creation for common scenarios
#------------------------------------------------------------------------------

variable "quick_users" {
  description = "Simplified user creation - just username, group, and optional overrides"
  type = map(object({
    group       = string
    permissions = optional(string) # Inherits from group template if not set
    enabled     = optional(bool, true)
  }))
  default = {}
}
