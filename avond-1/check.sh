#!/usr/bin/env bash
# Controleer je eigen werk per lab.
#
#   ./check.sh 05      controleer lab 05
#   ./check.sh all     controleer lab 00 t/m 09
#
# Groen = goed, rood = nog niet goed, geel = let op (geen fout).
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NS=webshop
UC2=webshop-uc2

if [[ -t 1 ]]; then G=$'\e[32m'; R=$'\e[31m'; Y=$'\e[33m'; B=$'\e[1m'; N=$'\e[0m'; else G=; R=; Y=; B=; N=; fi
GOED=0; FOUT=0

ok()   { echo "  ${G}[OK]${N}   $*"; GOED=$((GOED+1)); }
nok()  { echo "  ${R}[FOUT]${N} $*"; FOUT=$((FOUT+1)); }
letop() { echo "  ${Y}[LET OP]${N} $*"; }
kop()  { echo; echo "${B}== Lab $1: $2${N}"; }

# check "omschrijving" commando...   -> OK als het commando slaagt
check() { local msg=$1; shift; if "$@" >/dev/null 2>&1; then ok "$msg"; else nok "$msg"; fi; }
# gelijk "omschrijving" verwacht werkelijk
gelijk() { if [[ "$3" == "$2" ]]; then ok "$1"; else nok "$1 (verwacht '$2', gevonden '${3:-leeg}')"; fi; }
# bevat "omschrijving" zoekterm tekst
bevat() { if [[ "$3" == *"$2"* ]]; then ok "$1"; else nok "$1"; fi; }

jp() { kubectl get "$@" 2>/dev/null; }   # gebruik: jp <type> <naam> -n <ns> -o jsonpath=...

aantal_endpoints() {
  kubectl get endpointslices -n "$1" -l "kubernetes.io/service-name=$2" \
    -o jsonpath='{range .items[*].endpoints[*]}{.addresses[0]}{"\n"}{end}' 2>/dev/null | grep -c . || true
}

# Draait een kortlevende pod en geeft 0 terug als hij de URL kan ophalen.
pod_wget() {
  local ns=$1 url=$2 naam="check-$RANDOM"
  kubectl run "$naam" -n "$ns" --rm -i --restart=Never --quiet --image=busybox:1.36 \
    --labels="app=check-sh" -- wget -qO- -T 3 "$url" >/dev/null 2>&1
}

gateway_adres() {
  jp gateway "$2" -n "$1" -o jsonpath='{.status.addresses[0].value}'
}

lab00() {
  kop 00 "Eigen AKS-cluster"
  if ! kubectl cluster-info >/dev/null 2>&1; then nok "kubectl heeft verbinding met een cluster (draai az aks get-credentials)"; return; fi
  ok "kubectl heeft verbinding met een cluster"
  local ready
  ready=$(kubectl get nodes --no-headers 2>/dev/null | awk '$2=="Ready"' | wc -l)
  if (( ready >= 3 )); then ok "$ready nodes Ready"; else nok "minstens 3 nodes Ready (gevonden: $ready)"; fi
  check "namespace $NS bestaat" kubectl get ns "$NS"
  local ctxns
  ctxns=$(kubectl config view --minify -o jsonpath='{..namespace}')
  [[ "$ctxns" == "$NS" ]] && ok "standaard-namespace van je context is $NS" || letop "standaard-namespace is '${ctxns:-default}', handig is: kubectl config set-context --current --namespace=$NS"
  local dp
  dp=$(jp pods -n kube-system -l k8s-app=cilium -o name | wc -l)
  (( dp > 0 )) && ok "Cilium draait (nodig voor NetworkPolicies in lab 06)" || nok "Cilium draait niet: is het cluster gemaakt met --network-dataplane cilium?"
}

lab01() {
  kop 01 "Zelf een Pod bouwen"
  local f="$DIR/01-yaml-en-pod/pod.yaml"
  if [[ ! -f "$f" ]]; then nok "01-yaml-en-pod/pod.yaml bestaat"; return; fi
  ok "01-yaml-en-pod/pod.yaml bestaat"
  if kubectl apply --dry-run=server -f "$f" >/dev/null 2>&1; then
    ok "pod.yaml wordt geaccepteerd door de API-server"
  else
    nok "pod.yaml wordt geaccepteerd door de API-server (kubectl apply -f pod.yaml --dry-run=server)"; return
  fi
  veld() { kubectl create --dry-run=client -f "$f" -o jsonpath="$1" 2>/dev/null; }
  gelijk "kind is Pod" "Pod" "$(veld '{.kind}')"
  gelijk "naam is frontend" "frontend" "$(veld '{.metadata.name}')"
  gelijk "namespace is $NS" "$NS" "$(veld '{.metadata.namespace}')"
  gelijk "label app=webshop-frontend" "webshop-frontend" "$(veld '{.metadata.labels.app}')"
  gelijk "image is nginx-unprivileged 1.27-alpine" "nginxinc/nginx-unprivileged:1.27-alpine" "$(veld '{.spec.containers[0].image}')"
  gelijk "containerPort is 8080" "8080" "$(veld '{.spec.containers[0].ports[0].containerPort}')"
  if kubectl apply --dry-run=server -f "$DIR/01-yaml-en-pod/kapot-pod.yaml" >/dev/null 2>&1; then
    ok "extra: kapot-pod.yaml is hersteld"
  else
    letop "extra: kapot-pod.yaml bevat nog fouten (niet verplicht)"
  fi
}

lab02() {
  kop 02 "Deployment, rollout en rollback"
  if ! jp deploy api -n "$NS" >/dev/null; then nok "Deployment api bestaat in namespace $NS"; return; fi
  ok "Deployment api bestaat"
  gelijk "selector is app=webshop-api" "webshop-api" "$(jp deploy api -n $NS -o jsonpath='{.spec.selector.matchLabels.app}')"
  gelijk "pods hebben label tier=backend" "backend" "$(jp deploy api -n $NS -o jsonpath='{.spec.template.metadata.labels.tier}')"
  local img
  img=$(jp deploy api -n "$NS" -o jsonpath='{.spec.template.spec.containers[0].image}')
  gelijk "image is podinfo 6.17.0 (na de rollback)" "ghcr.io/stefanprodan/podinfo:6.17.0" "$img"
  local ready
  ready=$(jp deploy api -n "$NS" -o jsonpath='{.status.readyReplicas}')
  (( ${ready:-0} >= 2 )) && ok "${ready} replicas Ready" || nok "minstens 2 replicas Ready (gevonden: ${ready:-0})"
  bevat "readinessProbe op /readyz" "/readyz" "$(jp deploy api -n $NS -o jsonpath='{.spec.template.spec.containers[0].readinessProbe.httpGet.path}')"
  bevat "livenessProbe op /healthz" "/healthz" "$(jp deploy api -n $NS -o jsonpath='{.spec.template.spec.containers[0].livenessProbe.httpGet.path}')"
  gelijk "CPU-request is 100m" "100m" "$(jp deploy api -n $NS -o jsonpath='{.spec.template.spec.containers[0].resources.requests.cpu}')"
  local rev
  rev=$(kubectl rollout history deploy/api -n "$NS" 2>/dev/null | grep -cE '^[0-9]+')
  (( rev >= 3 )) && ok "rollout-geschiedenis heeft $rev revisies" || letop "rollout-geschiedenis heeft $rev revisies: heb je de update én de rollback gedaan?"
  local fe
  fe=$(jp deploy frontend -n "$NS" -o jsonpath='{.status.readyReplicas}')
  (( ${fe:-0} >= 1 )) && ok "Deployment frontend draait" || nok "Deployment frontend draait (kubectl apply -f 02-deployment/frontend.yaml)"
}

lab03() {
  kop 03 "Secrets, Job en CronJob"
  check "Secret db bestaat" kubectl get secret db -n "$NS"
  gelijk "Secret db heeft POSTGRES_USER=webshop" "webshop" "$(jp secret db -n $NS -o jsonpath='{.data.POSTGRES_USER}' | base64 -d 2>/dev/null)"
  gelijk "Secret db heeft POSTGRES_PASSWORD=training-only-123" "training-only-123" "$(jp secret db -n $NS -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d 2>/dev/null)"
  gelijk "Secret db heeft POSTGRES_DB=webshop" "webshop" "$(jp secret db -n $NS -o jsonpath='{.data.POSTGRES_DB}' | base64 -d 2>/dev/null)"
  gelijk "Secret api-token heeft sleutel token" "s3cr3t-abc123" "$(jp secret api-token -n $NS -o jsonpath='{.data.token}' | base64 -d 2>/dev/null)"
  gelijk "Secret webshop-tls is van type kubernetes.io/tls" "kubernetes.io/tls" "$(jp secret webshop-tls -n $NS -o jsonpath='{.type}')"
  bevat "certificaat in webshop-tls is voor shop.example.nl" "shop.example.nl" "$(jp secret webshop-tls -n $NS -o jsonpath='{.data.tls\.crt}' | base64 -d 2>/dev/null | openssl x509 -noout -subject 2>/dev/null)"
  bevat "API_TOKEN staat in de API-pods" "s3cr3t-abc123" "$(kubectl exec -n "$NS" deploy/api -- printenv API_TOKEN 2>/dev/null)"
  if jp job seed -n "$NS" >/dev/null; then
    ok "Job seed bestaat"
    gelijk "backoffLimit is 2" "2" "$(jp job seed -n $NS -o jsonpath='{.spec.backoffLimit}')"
    gelijk "seed-pods hebben label tier=batch" "batch" "$(jp job seed -n $NS -o jsonpath='{.spec.template.metadata.labels.tier}')"
    bevat "seed-pods laden de Secret db (envFrom)" "db" "$(jp job seed -n $NS -o jsonpath='{.spec.template.spec.containers[0].envFrom[*].secretRef.name}')"
    if [[ "$(jp job seed -n $NS -o jsonpath='{.status.succeeded}')" == "1" ]]; then
      ok "Job seed is geslaagd (de database bestaat dus al)"
    elif [[ "$(jp job seed -n $NS -o jsonpath='{.status.conditions[?(@.type=="Failed")].status}')" == "True" ]]; then
      ok "Job seed is gefaald zoals verwacht: $(jp job seed -n $NS -o jsonpath='{.status.conditions[?(@.type=="Failed")].reason}')"
    else
      letop "Job seed is nog bezig (kubectl get pods -l job-name=seed -w)"
    fi
  else
    letop "Job seed bestaat niet (meer). Na een uur ruimt ttlSecondsAfterFinished hem op; anders: maak hem aan"
  fi
  if ! jp cronjob rapportage -n "$NS" >/dev/null; then nok "CronJob rapportage bestaat"; return; fi
  ok "CronJob rapportage bestaat"
  gelijk "schedule is 0 2 * * *" "0 2 * * *" "$(jp cronjob rapportage -n $NS -o jsonpath='{.spec.schedule}')"
  gelijk "concurrencyPolicy is Forbid" "Forbid" "$(jp cronjob rapportage -n $NS -o jsonpath='{.spec.concurrencyPolicy}')"
  gelijk "rapportage-pods hebben label tier=batch" "batch" "$(jp cronjob rapportage -n $NS -o jsonpath='{.spec.jobTemplate.spec.template.metadata.labels.tier}')"
  local tz
  tz=$(jp cronjob rapportage -n "$NS" -o jsonpath='{.spec.timeZone}')
  [[ "$tz" == "Europe/Amsterdam" ]] && ok "timeZone is Europe/Amsterdam" || letop "geen timeZone Europe/Amsterdam: de rapportage draait om 02:00 UTC (optioneel)"
  local handmatig
  handmatig=$(kubectl get jobs -n "$NS" -o jsonpath='{range .items[?(@.metadata.annotations.cronjob\.kubernetes\.io/instantiate=="manual")]}{.metadata.name}{"\n"}{end}' 2>/dev/null | grep -c . || true)
  (( handmatig > 0 )) && ok "de rapportage is handmatig gestart" || nok "de rapportage is handmatig gestart (kubectl create job rapportage-test --from=cronjob/rapportage)"
}

lab04() {
  kop 04 "Services"
  gelijk "Service api is ClusterIP" "ClusterIP" "$(jp svc api -n $NS -o jsonpath='{.spec.type}')"
  gelijk "Service api luistert op 9898" "9898" "$(jp svc api -n $NS -o jsonpath='{.spec.ports[0].port}')"
  local e
  e=$(aantal_endpoints "$NS" api); (( e > 0 )) && ok "Service api heeft $e endpoints" || nok "Service api heeft endpoints (klopt de selector?)"
  gelijk "Service frontend selecteert app=webshop-frontend" "webshop-frontend" "$(jp svc frontend -n $NS -o jsonpath='{.spec.selector.app}')"
  gelijk "Service frontend luistert op 80" "80" "$(jp svc frontend -n $NS -o jsonpath='{.spec.ports[0].port}')"
  gelijk "Service frontend stuurt naar poort 8080" "8080" "$(jp svc frontend -n $NS -o jsonpath='{.spec.ports[0].targetPort}')"
  e=$(aantal_endpoints "$NS" frontend); (( e > 0 )) && ok "Service frontend heeft $e endpoints" || nok "Service frontend heeft endpoints"
  local out
  out=$(kubectl exec -n "$NS" deploy/frontend -- wget -qO- -T 5 http://frontend/api/info 2>/dev/null)
  bevat "frontend -> api werkt via DNS (http://frontend/api/info)" '"version"' "$out"
  jp svc frontend-lb -n "$NS" >/dev/null && letop "Service frontend-lb bestaat nog: verwijder hem (kost een publiek IP)"
  return 0
}

lab05() {
  kop 05 "Gateway API"
  check "Helm-release eg (Envoy Gateway) is geïnstalleerd" helm status eg -n envoy-gateway-system
  gelijk "GatewayClass eg is Accepted" "True" "$(jp gatewayclass eg -o jsonpath='{.status.conditions[?(@.type=="Accepted")].status}')"
  gelijk "Gateway webshop is Programmed" "True" "$(jp gateway webshop -n $NS -o jsonpath='{.status.conditions[?(@.type=="Programmed")].status}')"
  gelijk "HTTPRoute webshop is Accepted" "True" "$(jp httproute webshop -n $NS -o jsonpath='{.status.parents[0].conditions[?(@.type=="Accepted")].status}')"
  gelijk "HTTPRoute webshop heeft alle backends gevonden" "True" "$(jp httproute webshop -n $NS -o jsonpath='{.status.parents[0].conditions[?(@.type=="ResolvedRefs")].status}')"
  local gw
  gw=$(gateway_adres "$NS" webshop)
  if [[ -z "$gw" ]]; then nok "Gateway webshop heeft een publiek adres"; return; fi
  ok "Gateway webshop heeft adres $gw"
  bevat "http://$gw/ toont de Webshop" "Webshop" "$(curl -s -m 10 "http://$gw/")"
  bevat "http://$gw/api/info geeft de API-versie" '"version"' "$(curl -s -m 10 "http://$gw/api/info")"
}

lab06() {
  kop 06 "Network policies"
  check "NetworkPolicy default-deny-ingress bestaat" kubectl get netpol default-deny-ingress -n "$NS"
  gelijk "default-deny-ingress geldt voor alle pods" "{}" "$(jp netpol default-deny-ingress -n $NS -o jsonpath='{.spec.podSelector}')"
  check "NetworkPolicy frontend-from-gateway bestaat" kubectl get netpol frontend-from-gateway -n "$NS"
  check "NetworkPolicy api-from-frontend bestaat" kubectl get netpol api-from-frontend -n "$NS"
  check "NetworkPolicy db-from-batch bestaat" kubectl get netpol db-from-batch -n "$NS"
  local gw
  gw=$(gateway_adres "$NS" webshop)
  [[ -n "$gw" ]] && bevat "website werkt nog via de Gateway (inclusief /api)" '"version"' "$(curl -s -m 10 "http://$gw/api/info")"
  bevat "frontend mag bij de api" '"version"' "$(kubectl exec -n "$NS" deploy/frontend -- wget -qO- -T 5 http://api:9898/api/info 2>/dev/null)"
  echo "  ... test met een willekeurige pod (duurt even)"
  if pod_wget "$NS" "http://api:9898/api/info"; then nok "een willekeurige pod wordt tegengehouden door de api"; else ok "een willekeurige pod wordt tegengehouden door de api"; fi
}

lab07() {
  kop 07 "Storage"
  gelijk "PVC db-data is Bound" "Bound" "$(jp pvc db-data -n $NS -o jsonpath='{.status.phase}')"
  gelijk "PVC db-data gebruikt StorageClass managed-csi" "managed-csi" "$(jp pvc db-data -n $NS -o jsonpath='{.spec.storageClassName}')"
  gelijk "PVC db-data is ReadWriteOnce" "ReadWriteOnce" "$(jp pvc db-data -n $NS -o jsonpath='{.spec.accessModes[0]}')"
  bevat "Deployment db gebruikt de PVC" "db-data" "$(jp deploy db -n $NS -o jsonpath='{.spec.template.spec.volumes[*].persistentVolumeClaim.claimName}')"
  gelijk "database draait" "1" "$(jp deploy db -n $NS -o jsonpath='{.status.readyReplicas}')"
  local n
  n=$(kubectl exec -n "$NS" deploy/db -- psql -U webshop -d webshop -tAc "SELECT count(*) FROM bestellingen" 2>/dev/null)
  (( ${n:-0} > 0 )) && ok "database heeft $n bestellingen" || nok "database heeft bestellingen (draai de seed-Job opnieuw, opdracht 4)"
}

lab08() {
  kop 08 "Scaling"
  if ! jp hpa api -n "$NS" >/dev/null; then nok "HorizontalPodAutoscaler api bestaat"; return; fi
  ok "HorizontalPodAutoscaler api bestaat"
  gelijk "minReplicas is 2" "2" "$(jp hpa api -n $NS -o jsonpath='{.spec.minReplicas}')"
  gelijk "maxReplicas is 8" "8" "$(jp hpa api -n $NS -o jsonpath='{.spec.maxReplicas}')"
  gelijk "doel is 50% CPU" "50" "$(jp hpa api -n $NS -o jsonpath='{.spec.metrics[0].resource.target.averageUtilization}')"
  local cur
  cur=$(jp hpa api -n "$NS" -o jsonpath='{.status.currentMetrics[0].resource.current.averageUtilization}')
  [[ -n "$cur" ]] && ok "HPA ziet het CPU-gebruik (nu ${cur}%)" || letop "HPA ziet nog geen CPU-gebruik (wacht een minuut)"
  local lt
  lt=$(kubectl get netpol -n "$NS" -o jsonpath='{range .items[*]}{.spec.ingress[*].from[*].podSelector.matchLabels.role}{"\n"}{end}' 2>/dev/null | grep -c loadtest || true)
  (( lt > 0 )) && ok "een NetworkPolicy laat role=loadtest toe" || letop "geen NetworkPolicy voor role=loadtest gevonden (opdracht 3)"
  local max
  max=$(jp hpa api -n "$NS" -o jsonpath='{.status.desiredReplicas}')
  echo "  HPA wil nu ${max:-?} replicas."
}

lab09() {
  kop 09 "Usecase 2: Break & Fix"
  if ! kubectl get ns "$UC2" >/dev/null 2>&1; then nok "namespace $UC2 bestaat (kubectl apply -f 09-usecase2-break-fix/manifests/)"; return; fi
  local e
  e=$(aantal_endpoints "$UC2" api); (( e > 0 )) && ok "Service api heeft endpoints" || nok "Service api heeft endpoints"
  gelijk "Service frontend stuurt naar de juiste containerpoort" "8080" "$(jp svc frontend -n $UC2 -o jsonpath='{.spec.ports[0].targetPort}')"
  gelijk "PVC db-data is Bound" "Bound" "$(jp pvc db-data -n $UC2 -o jsonpath='{.status.phase}')"
  gelijk "database draait" "1" "$(jp deploy db -n $UC2 -o jsonpath='{.status.readyReplicas}')"
  gelijk "Job seed is afgerond" "True" "$(jp job seed -n $UC2 -o jsonpath='{.status.conditions[?(@.type=="Complete")].status}')"
  bevat "frontend mag bij de api" '"version"' "$(kubectl exec -n "$UC2" deploy/frontend -- wget -qO- -T 5 http://api:9898/api/info 2>/dev/null)"
  local gw
  gw=$(gateway_adres "$UC2" webshop-uc2)
  if [[ -z "$gw" ]]; then nok "Gateway webshop-uc2 heeft een publiek adres"; return; fi
  bevat "http://$gw/api/info geeft API versie 6.17.0" '6.17.0' "$(curl -s -m 10 "http://$gw/api/info")"
}

[[ $# -eq 1 ]] || { echo "Gebruik: $0 <00-09|all>"; exit 1; }
case "$1" in
  all) for l in 00 01 02 03 04 05 06 07 08 09; do "lab$l"; done ;;
  [0-9]) "lab0$1" ;;
  0[0-9]) "lab$1" ;;
  *) echo "Onbekend lab: $1 (gebruik 00-09 of all)"; exit 1 ;;
esac

echo
if (( FOUT == 0 )); then
  echo "${G}${B}Alles goed: $GOED controles geslaagd.${N}"
else
  echo "${R}${B}$FOUT van $((GOED+FOUT)) controles nog niet goed.${N} Kijk bij de hints in de README van het lab."
  exit 1
fi
