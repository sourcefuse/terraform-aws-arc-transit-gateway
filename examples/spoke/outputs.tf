output "attachment_id" {
  description = "Attachment ID, passed to the hub stack's spoke_attachment_ids"
  value       = module.spoke_attachment.attachment_id
}
