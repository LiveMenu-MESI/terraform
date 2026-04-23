#!/usr/bin/env bash
# Reactiva la infraestructura desde el modo reposo.
# Uso: bash wake.sh

set -euo pipefail

PROJECT="livemenu-sec"
REGION="us-central1"
SQL_INSTANCE="livemenu-postgres"

echo "==> Iniciando Cloud SQL..."
gcloud sql instances patch "$SQL_INSTANCE" \
  --activation-policy=ALWAYS \
  --project="$PROJECT" \
  --quiet

echo "==> Restaurando Keycloak a 1 instancia mínima..."
gcloud run services update livemenu-keycloak \
  --region="$REGION" \
  --project="$PROJECT" \
  --min-instances=1 \
  --quiet 2>/dev/null || true

echo ""
echo "✓ Infraestructura activa."
echo "  - Cloud SQL: iniciando (espera ~1-2 min antes de probar la app)"
echo ""
echo "Verifica:"
echo "  gcloud sql instances describe $SQL_INSTANCE --project=$PROJECT --format='value(state)'"
