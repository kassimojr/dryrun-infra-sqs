output "transactions_in_queue_url" {
  description = "URL da fila FIFO de entrada"
  value       = aws_sqs_queue.transactions_in.url
}

output "transactions_in_queue_arn" {
  description = "ARN da fila FIFO de entrada"
  value       = aws_sqs_queue.transactions_in.arn
}

output "transactions_in_dlq_arn" {
  description = "ARN da DLQ da fila de entrada"
  value       = aws_sqs_queue.transactions_in_dlq.arn
}

output "rejected_queue_url" {
  description = "URL da fila de rejeitados"
  value       = aws_sqs_queue.rejected.url
}

output "rejected_queue_arn" {
  description = "ARN da fila de rejeitados"
  value       = aws_sqs_queue.rejected.arn
}

output "rejected_dlq_arn" {
  description = "ARN da DLQ da fila de rejeitados"
  value       = aws_sqs_queue.rejected_dlq.arn
}

output "alerts_topic_arn" {
  description = "ARN do tópico SNS de alertas"
  value       = aws_sns_topic.alerts.arn
}
