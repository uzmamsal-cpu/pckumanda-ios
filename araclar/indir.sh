#!/bin/bash
# Son yeşil derlemenin .ipa'sını indirir, şifresini açar, iphone/ klasörüne koyar.  bash araclar/indir.sh [çalışma no]
set -euo pipefail
cd "$(dirname "$0")/.."
R=${1:-$(gh run list -s success -L1 --json databaseId -q '.[0].databaseId')}
rm -rf cikti && gh run download "$R" -n iphone -D cikti
mkdir -p iphone
openssl enc -d -aes-256-cbc -pbkdf2 -in cikti/cikti/PCKumanda.ipa.sifreli -out iphone/PCKumanda.ipa -pass file:.ipa-sifre
unzip -tq iphone/PCKumanda.ipa
