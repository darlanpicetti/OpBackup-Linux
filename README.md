# OpBackup Linux (restic + linha de comando)

Backup de um servidor **Linux/CentOS** para o destino S3 do OpBackup, sem agente compilado e sem MSI.

No CT/VM: três artefatos locais + um comando. Segredos **não** vão para o Git.

```
site.env          ← você preenche (chmod 600)
restic            ← o install baixa o binário oficial (não é o agente Windows)
systemd timer     ← ou cron, se não houver systemd
```

## No servidor (CentOS 7+ / Rocky / Alma / RHEL)

```bash
# 1) No painel OpBackup: cliente + destino S3 (bucket/prefixo/IAM só deste cliente).
# 2) Copie site.env.example → /root/site.env e preencha (nunca commite).
# 3) Clone (quando o GitHub existir) ou copie esta pasta.

git clone git@github.com:darlanpicetti/OpBackup-Linux.git
cd OpBackup-Linux
sudo ./install.sh --env /root/site.env
```

Depois, na mão:

```bash
sudo opbackup-linux backup
sudo opbackup-linux snapshots
sudo opbackup-linux restore latest /mnt/restore
sudo opbackup-linux forget
```

## O que o instalador faz

1. Valida `site.env`
2. Instala `bzip2`/`curl` se faltar
3. Baixa restic oficial (linux_amd64, estático — serve no CentOS 7)
4. Copia scripts para `/opt/opbackup-linux`
5. Grava `/etc/opbackup/site.env` mode 600
6. `restic init` no repositório (ignora se já existir)
7. Liga timer systemd diário (ou linha de cron)

## Segredos (nunca no GitHub)

- `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`
- `RESTIC_PASSWORD` (a mesma do destino no painel)
- `site.env` preenchido

## Painel OpBackup

Este kit **grava no mesmo repositório restic/S3** do destino. Não fala mTLS com o hub.

| No painel | Neste kit |
|-----------|-----------|
| Destino S3 do cliente | `RESTIC_REPOSITORY` + chaves + senha restic |
| Job / Máquinas / Restaurar | não aparece — use `backup` / `restore` aqui |
| Isolamento por prefixo | **obrigatório**: destino próprio, não reusar o da TOTALLIFE/DCSERVER |

Se no futuro quiser job e restore pelo painel, aí sim entra o agente Go. Este repo é o caminho CLI.

## Destino — formato restic

O agente Windows monta `s3:<endpoint>/<bucket>/<prefixo>`. Exemplos (sem credencial):

```
# Wasabi
RESTIC_REPOSITORY=s3:s3.wasabisys.com/meu-bucket/cliente-restic

# AWS
RESTIC_REPOSITORY=s3:s3.us-east-1.amazonaws.com/meu-bucket/cliente-restic
AWS_DEFAULT_REGION=us-east-1
```

Pegue bucket, prefixo, endpoint, região e senha restic no cadastro do **destino** no painel. IAM com permissão só naquele prefixo.
