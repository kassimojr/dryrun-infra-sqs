# dryrun-infra-sqs
Terraform das filas: dryrun-transactions-in.fifo + DLQ, dryrun-rejected + DLQ, redrive maxReceiveCount=3, visibility timeout 900s, long polling 20s, alarme >1000 msgs → SNS.
