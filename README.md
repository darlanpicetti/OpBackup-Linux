# OpBackup Linux

Backup de um Linux (CentOS 7+) para o S3 do OpBackup. **Público.** Um script. Sem agente Windows.

## Rodar

No painel: cadastre um **destino S3 só deste cliente**. Depois, no servidor:

```bash
curl -fsSL https://raw.githubusercontent.com/darlanpicetti/OpBackup-Linux/main/opbackup.sh -o opbackup.sh
chmod +x opbackup.sh
sudo ./opbackup.sh setup
sudo opbackup backup
```

O `setup` pergunta repositório, chaves, senha restic e pastas; baixa o restic oficial; agenda todo dia às 02:30.

Se preferir arquivo:

```bash
cp site.env.example site.env   # preencha, chmod 600
sudo ./opbackup.sh setup --env ./site.env
```

```bash
sudo opbackup snapshots
sudo opbackup restore latest /mnt/restore
```

## site.env (nunca no Git)

```
RESTIC_REPOSITORY=s3:s3.wasabisys.com/bucket/prefixo-do-cliente
AWS_DEFAULT_REGION=us-east-1
AWS_ACCESS_KEY_ID=...
AWS_SECRET_ACCESS_KEY=...
RESTIC_PASSWORD=...          # a mesma do destino no painel
BACKUP_PATHS="/dados /etc"
```

Wasabi: `s3:s3.wasabisys.com/bucket/prefixo`  
AWS: `s3:s3.us-east-1.amazonaws.com/bucket/prefixo`

## O que isto não faz

Não aparece em Máquinas / Execuções / Restaurar do painel. Restore é neste servidor. Cada cliente tem o **próprio** prefixo S3.
