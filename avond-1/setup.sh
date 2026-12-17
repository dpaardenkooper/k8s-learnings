#!/usr/bin/env bash
# Zet je cluster in de startsituatie van een lab, zodat je altijd mee kunt doen.
#
#   ./setup.sh 05      startsituatie van lab 05 (alles uit lab 00 t/m 04 staat klaar)
#   ./setup.sh eind    de complete Webshop zoals hij na deze avond hoort te zijn
#
# Het script past de manifests uit webshop/ toe. Wat je zelf al hebt gemaakt,
# wordt overschreven met de eindstand van de eerdere labs.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
W="$DIR/webshop"
NS=webshop
ENVOY_GATEWAY_VERSION=v1.10.1

usage() {
  echo "Gebruik: $0 <lab>   (01 t/m 09, of 'eind')"
  exit 1
}

[[ $# -eq 1 ]] || usage
case "$1" in
  0[1-9]) LAB=$((10#$1)) ;;
  [1-9])  LAB=$1 ;;
  eind)   LAB=10 ;;
  *)      usage ;;
esac

stap() { echo; echo ">>> $*"; }

wacht_op_deployment() {
  kubectl -n "$NS" rollout status "deployment/$1" --timeout=180s
}

installeer_envoy_gateway() {
  if helm status eg -n envoy-gateway-system >/dev/null 2>&1; then
    echo "Envoy Gateway is al geïnstalleerd."
  else
    helm install eg oci://docker.io/envoyproxy/gateway-helm \
      --version "$ENVOY_GATEWAY_VERSION" \
      --namespace envoy-gateway-system --create-namespace
  fi
  kubectl wait --timeout=5m -n envoy-gateway-system deployment/envoy-gateway --for=condition=Available
}

seed_opnieuw() {
  # Een afgeronde Job kun je niet opnieuw starten: eerst verwijderen.
  kubectl -n "$NS" delete job seed --ignore-not-found
  kubectl apply -f "$W/35-seed-job.yaml"
  kubectl -n "$NS" wait --for=condition=complete job/seed --timeout=180s
}

kubectl cluster-info >/dev/null || { echo "Geen verbinding met je cluster. Draai eerst az aks get-credentials (lab 00)."; exit 1; }

stap "Namespace $NS"
kubectl apply -f "$W/00-namespace.yaml"
kubectl config set-context --current --namespace="$NS" >/dev/null

if (( LAB >= 3 )); then
  stap "Lab 02: Deployments api en frontend"
  kubectl -n "$NS" delete pod frontend api --ignore-not-found   # losse pods uit lab 01
  # De selector van een Deployment kun je niet wijzigen. Klopt hij niet, dan opnieuw aanmaken.
  for d in api:webshop-api frontend:webshop-frontend; do
    naam=${d%%:*}; label=${d##*:}
    huidig=$(kubectl -n "$NS" get deploy "$naam" -o jsonpath='{.spec.selector.matchLabels.app}' 2>/dev/null || true)
    if [[ -n "$huidig" && "$huidig" != "$label" ]]; then
      echo "Deployment $naam heeft selector app=$huidig in plaats van app=$label: opnieuw aanmaken."
      kubectl -n "$NS" delete deploy "$naam"
    fi
  done
  kubectl apply -f "$W/10-api.yaml" -f "$W/20-frontend.yaml"
  wacht_op_deployment api
  wacht_op_deployment frontend
fi

if (( LAB >= 4 )); then
  stap "Lab 03: Secrets db, api-token en webshop-tls"
  kubectl apply -f "$DIR/03-job-cronjob/db-secret.yaml"
  kubectl -n "$NS" create secret generic api-token --from-literal=token=s3cr3t-abc123 \
    --dry-run=client -o yaml | kubectl apply -f -
  if ! kubectl -n "$NS" get secret webshop-tls >/dev/null 2>&1; then
    tmp=$(mktemp -d)
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
      -keyout "$tmp/tls.key" -out "$tmp/tls.crt" -subj "/CN=shop.example.nl" 2>/dev/null
    kubectl -n "$NS" create secret tls webshop-tls --cert="$tmp/tls.crt" --key="$tmp/tls.key"
    rm -rf "$tmp"
  fi
  kubectl apply -f "$W/10-api.yaml"     # API_TOKEN uit de Secret api-token

  stap "Lab 03: seed-Job en CronJob rapportage"
  kubectl apply -f "$W/40-cronjob.yaml"
  # De seed-Job faalt zolang er geen database is (die komt in lab 07). Dat is de bedoeling.
  kubectl -n "$NS" get job seed >/dev/null 2>&1 || kubectl apply -f "$W/35-seed-job.yaml"
fi

if (( LAB >= 5 )); then
  stap "Lab 04: Services api en frontend"
  kubectl apply -f "$W/11-api-service.yaml" -f "$W/21-frontend-service.yaml"
  kubectl -n "$NS" delete svc frontend-lb --ignore-not-found
fi

if (( LAB >= 6 )); then
  stap "Lab 05: Envoy Gateway, Gateway en HTTPRoute"
  installeer_envoy_gateway
  kubectl apply -f "$W/50-gateway.yaml"
  kubectl -n "$NS" wait --for=condition=Programmed gateway/webshop --timeout=300s
fi

if (( LAB >= 7 )); then
  stap "Lab 06: NetworkPolicies"
  kubectl apply -f "$W/60-networkpolicy.yaml"
fi

if (( LAB >= 8 )); then
  stap "Lab 07: database met PersistentVolumeClaim en gevulde tabel"
  kubectl apply -f "$W/30-db.yaml"
  wacht_op_deployment db
  if [[ "$(kubectl -n "$NS" get job seed -o jsonpath='{.status.succeeded}' 2>/dev/null)" == "1" ]]; then
    echo "Seed-Job is al geslaagd."
  else
    seed_opnieuw
  fi
fi

if (( LAB >= 10 )); then
  stap "Lab 08: HorizontalPodAutoscaler"
  kubectl apply -f "$W/70-hpa.yaml"
fi

if (( LAB == 9 )); then
  stap "Lab 09 gebruikt de Gateway-controller uit lab 05"
  kubectl -n "$NS" delete deploy loadgen --ignore-not-found
fi

echo
if (( LAB == 10 )); then
  echo "Klaar: de complete Webshop staat in namespace $NS."
else
  printf "Klaar: je cluster staat in de startsituatie van lab %02d.\n" "$LAB"
fi
