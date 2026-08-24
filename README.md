# dryrun-infra-sqs

Terraform das filas SQS do dry-run "Processamento Lote EKS + MSK (versão SQS)":
fila FIFO de entrada + DLQ, fila standard de rejeitados + DLQ, tópico SNS de alertas
e alarmes CloudWatch. Faz parte do conjunto de repositórios descrito em
`dryrun-infra-core/docs/CONTRACTS.md`.

## Recursos criados

| Recurso | Nome | Configuração |
|---|---|---|
| Fila de entrada | `dryrun-transactions-in.fifo` | FIFO high throughput, visibility timeout 900s, long polling 20s, redrive maxReceiveCount=3 |
| DLQ de entrada | `dryrun-transactions-in-dlq.fifo` | FIFO, retenção 14 dias |
| Fila de rejeitados | `dryrun-rejected` | standard, visibility timeout 300s, long polling 20s, redrive maxReceiveCount=3 |
| DLQ de rejeitados | `dryrun-rejected-dlq` | standard, retenção 14 dias |
| Tópico SNS | `dryrun-alerts` | subscription de e-mail opcional via variável `alerts_email` |
| Alarme de profundidade | `dryrun-transactions-in-depth` | `ApproximateNumberOfMessagesVisible > 1000` por 5 períodos de 60s → SNS |
| Alarmes de DLQ | `dryrun-transactions-in-dlq-messages`, `dryrun-rejected-dlq-messages` | qualquer mensagem visível (> 0) → SNS |

## Por que cada configuração

- **FIFO + high throughput** (`deduplication_scope = messageGroup`,
  `fifo_throughput_limit = perMessageGroupId`): garante ordem por `MessageGroupId`
  (`customer_id`) e eleva o limite de throughput de 300 msg/s (fila inteira) para
  300 msg/s **por grupo**, essencial para o processamento em lote.
- **`content_based_deduplication = false`**: a deduplicação usa o
  `MessageDeduplicationId` explícito (= `transaction_id`), conforme o contrato de
  idempotência (RF5). Dedup por conteúdo poderia mascarar transações distintas com
  o mesmo corpo.
- **Visibility timeout 900s (entrada) / 300s (rejeitados)**: tempo em que a mensagem
  fica invisível após ser recebida. Precisa ser maior que o pior caso de
  processamento para evitar entrega duplicada a outro consumidor; 900s dá folga ao
  processor (chamadas SSM + Kafka), 300s basta para o fluxo mais simples de rejeitados.
- **Long polling 20s (`receive_wait_time_seconds`)**: o `ReceiveMessage` aguarda até
  20s por mensagens em vez de retornar vazio imediatamente — reduz chamadas vazias
  (custo) e latência de entrega.
- **Redrive `maxReceiveCount = 3`**: após 3 recebimentos sem exclusão (falhas de
  processamento), a mensagem vai para a DLQ correspondente, evitando loop infinito
  de reprocessamento ("poison pill").
- **Retenção de 14 dias nas DLQs**: prazo máximo do SQS, dando tempo de investigar
  e reprocessar mensagens que falharam.
- **Alarme de profundidade > 1000**: fila de entrada acumulando indica que o
  processor não está acompanhando a carga (backlog).
- **Alarmes de DLQ > 0** (boa prática adicional): qualquer mensagem em DLQ
  representa falha de processamento e deve ser investigada imediatamente.

## Outputs (contrato)

`transactions_in_queue_url`, `transactions_in_queue_arn`, `transactions_in_dlq_arn`,
`rejected_queue_url`, `rejected_queue_arn`, `rejected_dlq_arn`, `alerts_topic_arn` —
consumidos pelos demais stacks via `terraform_remote_state`.

## Backend remoto

Backend S3 com `key = dryrun-infra-sqs/terraform.tfstate`. Bucket e tabela de lock
são criados pelo bootstrap documentado no `dryrun-infra-core`. Inicialize com:

```bash
terraform init \
  -backend-config="bucket=dryrun-terraform-state-<account_id>" \
  -backend-config="region=us-east-1" \
  -backend-config="dynamodb_table=dryrun-terraform-lock"
```

## Uso

```bash
cd terraform
terraform init -backend=false   # validação local sem credenciais
terraform fmt -check
terraform validate
```

Para aplicar (após o bootstrap do backend no `dryrun-infra-core`):

```bash
terraform init -backend-config=...   # ver seção acima
terraform apply -var alerts_email="alguem@exemplo.com"
```

## CI

GitHub Actions (`.github/workflows/ci.yml`): `terraform fmt -check`,
`terraform init -backend=false` e `terraform validate`.
