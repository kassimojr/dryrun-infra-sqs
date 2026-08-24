provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "dryrun"
      ManagedBy = "terraform"
      Repo      = "dryrun-infra-sqs"
    }
  }
}

# DLQ da fila de entrada (FIFO) — retenção 14 dias
resource "aws_sqs_queue" "transactions_in_dlq" {
  name                      = "dryrun-transactions-in-dlq.fifo"
  fifo_queue                = true
  message_retention_seconds = 1209600 # 14 dias
}

# Fila de entrada FIFO com high throughput
resource "aws_sqs_queue" "transactions_in" {
  name                        = "dryrun-transactions-in.fifo"
  fifo_queue                  = true
  content_based_deduplication = false
  deduplication_scope         = "messageGroup"
  fifo_throughput_limit       = "perMessageGroupId"
  visibility_timeout_seconds  = 900
  receive_wait_time_seconds   = 20

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.transactions_in_dlq.arn
    maxReceiveCount     = 3
  })
}

# DLQ da fila de rejeitados — retenção 14 dias
resource "aws_sqs_queue" "rejected_dlq" {
  name                      = "dryrun-rejected-dlq"
  message_retention_seconds = 1209600 # 14 dias
}

# Fila standard de transações rejeitadas
resource "aws_sqs_queue" "rejected" {
  name                       = "dryrun-rejected"
  visibility_timeout_seconds = 300
  receive_wait_time_seconds  = 20

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.rejected_dlq.arn
    maxReceiveCount     = 3
  })
}

# Tópico SNS de alertas
resource "aws_sns_topic" "alerts" {
  name = "dryrun-alerts"
}

# Subscription de e-mail opcional (só criada se alerts_email for informado)
resource "aws_sns_topic_subscription" "alerts_email" {
  count     = var.alerts_email == "" ? 0 : 1
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alerts_email
}

# Alarme: profundidade da fila de entrada > 1000 (5 períodos de 60s)
resource "aws_cloudwatch_metric_alarm" "transactions_in_depth" {
  alarm_name          = "dryrun-transactions-in-depth"
  alarm_description   = "Fila dryrun-transactions-in.fifo com mais de 1000 mensagens visíveis"
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  statistic           = "Maximum"
  comparison_operator = "GreaterThanThreshold"
  threshold           = 1000
  evaluation_periods  = 5
  period              = 60
  treat_missing_data  = "notBreaching"

  dimensions = {
    QueueName = aws_sqs_queue.transactions_in.name
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
}

# Alarmes de DLQ: qualquer mensagem visível indica falha de processamento
locals {
  dlq_queues = {
    "transactions-in-dlq" = aws_sqs_queue.transactions_in_dlq.name
    "rejected-dlq"        = aws_sqs_queue.rejected_dlq.name
  }
}

resource "aws_cloudwatch_metric_alarm" "dlq_messages" {
  for_each = local.dlq_queues

  alarm_name          = "dryrun-${each.key}-messages"
  alarm_description   = "Mensagens presentes na DLQ ${each.value}"
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  statistic           = "Maximum"
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  evaluation_periods  = 1
  period              = 60
  treat_missing_data  = "notBreaching"

  dimensions = {
    QueueName = each.value
  }

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
}
