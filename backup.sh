#!/bin/bash
# Pelny backup wszystkich 5 tabel - uruchamialem w AWS CloudShell.
# Z konsoli wyskakiwal blad z uprawnieniami roli IAM, wiec zrobilem to komenda.
# Petla robi backup kazdej tabeli po kolei i nazywa go np. Accounts-full-backup.

for t in Accounts Profiles Sessions PlaybackEvents MyList; do
  aws dynamodb create-backup --table-name "$t" --backup-name "$t-full-backup"
done

# Backup przyrostowy (PITR) wlaczalem juz w konsoli:
# tabela -> Backups -> Point-in-time recovery -> Edit -> Turn on
