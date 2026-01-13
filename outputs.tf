output "transfer_user_arns" {
  description = "Map of Transfer Family user ARNs"
  value = {
    for username, user in aws_transfer_user.transfer_user : username => user.arn
  }
}

output "created_role_arns" {
  description = "Map of IAM role ARNs created for groups with create_role = true"
  value = {
    for name, role in aws_iam_role.group_role : name => role.arn
  }
}

output "user_names" {
  description = "List of created Transfer Family usernames"
  value       = keys(aws_transfer_user.transfer_user)
}

output "users_by_group" {
  description = "Map of users organized by their group"
  value = {
    for group_name in keys(var.user_groups) : group_name => [
      for username, user in aws_transfer_user.transfer_user : username
      if lookup(local.enabled_users[username], "group", "") == group_name
    ]
  }
}

output "server_endpoint" {
  description = "Transfer Family server endpoint for SFTP connections"
  value       = data.aws_transfer_server.transfer_server.endpoint
}

output "connection_info" {
  description = "Connection information for each user"
  value = {
    for username, user in aws_transfer_user.transfer_user : username => {
      endpoint = data.aws_transfer_server.transfer_server.endpoint
      username = username
      command  = "sftp ${username}@${data.aws_transfer_server.transfer_server.endpoint}"
    }
  }
}
