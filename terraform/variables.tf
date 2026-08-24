variable "region" {
  description = "Região AWS onde os recursos serão criados"
  type        = string
  default     = "us-east-1"
}

variable "alerts_email" {
  description = "E-mail para assinatura do tópico SNS de alertas (vazio = sem subscription)"
  type        = string
  default     = ""
}
