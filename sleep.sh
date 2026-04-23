#!/usr/bin/env bash
# Pone la infraestructura en modo reposo: detiene Cloud SQL.
# Uso: bash sleep.sh

set -euo pipefail

PROJECT="livemenu-sec"
REGION="us-central1"
SQL_INSTANCE="livemenu-postgres"

echo "==> Deteniendo Cloud SQL..."
gcloud sql instances patch "$SQL_INSTANCE" \
  --activation-policy=NEVER \
  --project="$PROJECT" \
  --quiet

echo "==> Escalando Keycloak a 0 instancias mínimas..."
gcloud run services update livemenu-keycloak \
  --region="$REGION" \
  --project="$PROJECT" \
  --min-instances=0 \
  --no-traffic \
  --quiet 2>/dev/null || true

echo ""
echo "✓ Infraestructura en reposo."
echo "  - Cloud SQL: detenido (datos conservados)"
echo "  - Keycloak:  escalado a 0 min-instancias"
echo ""
echo "Para reactivar: bash wake.sh"
