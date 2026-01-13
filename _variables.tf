variable "transfer_server_id" {
  description = "The ID of the AWS Transfer Family server."
  type        = string
}

variable "default_sftp_role_name" {
  description = "Default IAM role name for SFTP users (used when group doesn't specify a role)"
  type        = string
  default     = "_sftp_transferfamily_role"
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
      bucket_arns     = list(string)           # e.g., ["arn:aws:s3:::my-bucket"]
      allowed_actions = list(string)           # e.g., ["s3:GetObject", "s3:PutObject"]
      path_prefix     = optional(string, "*")  # e.g., "finance/*" or "*"
    }))
  }))
  default = {}
}

variable "transfer_users" {
  description = "Map of Transfer Family users"
  type = map(object({
    group                     = string
    permissions               = optional(string, "read_write")
    ssm_ssh_key_path          = optional(string)
    home_directory_type       = optional(string, "LOGICAL")
    custom_directory_mappings = optional(list(object({
      entry  = string
      target = string
    })))
  }))
  default = {}
}
