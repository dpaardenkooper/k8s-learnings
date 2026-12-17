# Uitwerking lab 09: Usecase 2, Break & Fix

## De vier fouten

| # | Bestand | Fout | Symptoom | Hoe vind je hem | Oplossing |
|---|---|---|---|---|---|
| 1 | `10-api.yaml` | Service `api` selecteert `app: webshop-api` **en** `tier: api`, de pods hebben `tier: backend` | Frontend toont "API niet bereikbaar" (502 op `/api/info`) | `kubectl get endpointslices -n webshop-uc2`: `api` heeft geen endpoints | Regel `tier: api` uit de selector halen |
| 2 | `20-frontend.yaml` | Service `frontend` heeft `targetPort: 80`, nginx-unprivileged luistert op 8080 | Gateway geeft `503` of een time-out | Endpoints zijn er wél, maar op poort 80. `kubectl describe svc frontend` versus `containerPort` | `targetPort: 8080` |
| 3 | `30-db.yaml` | StorageClass `premium-fast` bestaat niet | PVC en db-pod `Pending`, seed-Job faalt na 3 pogingen | `kubectl describe pvc db-data`: `storageclass.storage.k8s.io "premium-fast" not found` | `managed-csi` (of `managed-csi-premium`). PVC verwijderen en opnieuw maken |
| 4 | `60-networkpolicy.yaml` | `api-from-frontend` staat poort 8080 toe in plaats van 9898 | Ook na fix 1 nog "API niet bereikbaar"; `wget` vanuit de frontend-pod geeft een time-out | `kubectl describe netpol api-from-frontend` en vergelijk met de poort van de API | `port: 9898` |

## Volgorde van herstellen

De handigste volgorde is **van binnen naar buiten** voor de opslag en **van buiten naar binnen** voor het verkeer:

```bash
cd ~/k8s-learnings/avond-1/09-usecase2-break-fix/manifests

# fout 3: opslag
sed -i 's/premium-fast/managed-csi/' 30-db.yaml
kubectl -n webshop-uc2 scale deploy db --replicas=0
kubectl -n webshop-uc2 delete pvc db-data
kubectl apply -f 30-db.yaml                     # zet ook replicas weer op 1
kubectl -n webshop-uc2 delete job seed
kubectl apply -f 35-seed-job.yaml

# fout 2: frontend-service
sed -i 's/targetPort: 80$/targetPort: 8080/' 20-frontend.yaml
kubectl apply -f 20-frontend.yaml

# fout 1: api-selector
sed -i '/^    tier: api$/d' 10-api.yaml
kubectl apply -f 10-api.yaml

# fout 4: NetworkPolicy
# in api-from-frontend: port 8080 -> 9898 (alleen in die policy!)
kubectl apply -f 60-networkpolicy.yaml
```

Let op bij fout 1: `kubectl apply` verwijdert een sleutel uit de selector alleen als die in de vorige `apply` stond. Dat is hier zo, dus het werkt. Had iemand hem met `kubectl edit` toegevoegd, dan moet je hem ook zo weghalen.

## Wat had --dry-run=server gevonden?

**Geen van de vier.** Alle manifests zijn geldig: een selector die niets vindt, een verkeerde poort, een StorageClass die (nog) niet bestaat en een policy op de verkeerde poort zijn allemaal toegestaan. De API-server controleert de vorm, niet of het geheel werkt. Daarvoor heb je `describe`, events en endpoints nodig, of tests in een pijplijn.

## Hoe had het ontwikkelteam dit kunnen voorkomen?

- Eén bron van waarheid voor labels en poorten: een Helm chart of Kustomize-base met variabelen (avond 3)
- `helm lint`, `kubeconform` en policy-checks (bijvoorbeeld "elke Service moet endpoints hebben") in CI
- Uitrollen via GitOps naar een testomgeving die op het doelplatform (AKS) draait, niet "lokaal werkte het"
- Smoke tests na de deploy: `curl` op de Gateway en controleren dat de seed-Job `Complete` is

## Trainer-tips

- Laat tweetallen hun aanpak hardop vertellen voordat ze typen. De denkvraag (vijf stappen) is belangrijker dan de vier fixes.
- Na 15 minuten: geef plenair hint 1. Na 22 minuten: hint 2.
- Wie klaar is: laat ze voor een ander tweetal één nieuwe fout bedenken in hun eigen namespace `webshop`.
