# Lab 09: Usecase 2, Break & Fix

| | |
|---|---|
| **Tijd** | 30 minuten, in tweetallen |
| **Doel** | Je krijgt een set manifests die "bij de ontwikkelaar werkte" en maakt de applicatie werkend in je eigen cluster, met een vaste aanpak |
| **CKA-domein** | Troubleshooting (30% van het examen) |
| **Startsituatie** | Je cluster met Envoy Gateway en de GatewayClass `eg` uit lab 05. Achterstand? `./setup.sh 09` |

## Het verhaal

Het ontwikkelteam levert versie 2 van de Webshop aan in de map [`manifests/`](manifests/). Hun bericht: *"Alles staat erin, werkte bij mij lokaal. Kun je het even live zetten in namespace `webshop-uc2`? Het moet via een eigen Gateway bereikbaar zijn."*

Er zitten **vier fouten** in. Jullie taak: de Webshop v2 werkend krijgen.

### Klaar als

- [ ] `http://<adres van Gateway webshop-uc2>/` toont de Webshop met **"API versie 6.17.0"**
- [ ] De Job `seed` in `webshop-uc2` is `Complete`
- [ ] `./check.sh 09` geeft alles groen

Herstel de fouten **in de bestanden** en pas ze opnieuw toe. Zo heeft het ontwikkelteam straks ook een werkende versie.

> **Denkvraag vooraf**
> Je weet dat er vier fouten in zitten, maar niet welke. In welke volgorde ga je zoeken? Schrijf jullie aanpak in vijf stappen op voordat je iets toepast.

## Aanpak (zo doe je het ook in het echt)

1. **Lezen voor je toepast.** Welke objecten zitten erin? Welke labels, poorten, namen?
   ```bash
   cd ~/k8s-learnings/avond-1/09-usecase2-break-fix/manifests
   grep -h "^kind:" *.yaml | sort | uniq -c
   ```
2. **Laten controleren door de API-server**, zonder iets aan te maken:
   ```bash
   kubectl apply -f . --dry-run=server
   ```
3. **Toepassen en het overzicht bekijken:**
   ```bash
   kubectl apply -f .
   kubectl get all,pvc,gateway,httproute,networkpolicy -n webshop-uc2
   ```
4. **Van buiten naar binnen volgen.** Gateway, HTTPRoute, Service frontend, frontend-pods, Service api, api-pods, database. Waar stopt het?
5. **Per stap bewijs verzamelen** met `describe`, `events`, `endpointslices` en `logs`:
   ```bash
   kubectl get events -n webshop-uc2 --sort-by=.lastTimestamp
   kubectl get endpointslices -n webshop-uc2
   kubectl describe <object> -n webshop-uc2
   ```

Tip: zet tijdelijk de namespace als standaard, dan hoef je `-n webshop-uc2` niet steeds te typen:

```bash
kubectl config set-context --current --namespace=webshop-uc2
# en straks weer terug:
kubectl config set-context --current --namespace=webshop
```

<details>
<summary>Hint 1 (welke soorten fouten)</summary>

De vier fouten zitten in vier verschillende bestanden: een Service die geen pods vindt, een Service die naar de verkeerde poort stuurt, opslag die niet aangemaakt kan worden en een NetworkPolicy die het verkeer op de verkeerde poort toelaat.
</details>

<details>
<summary>Hint 2 (waar kijk je)</summary>

- Database `Pending`? `kubectl describe pvc db-data` en `kubectl get storageclass`
- Service zonder endpoints? Vergelijk `spec.selector` met `kubectl get pods --show-labels`
- Endpoints er wel, maar geen antwoord? Vergelijk `targetPort` met `containerPort`
- Job `seed` op `Failed`? Hij geeft na 3 pogingen op als de database er niet is. Herstel eerst de database, dan `kubectl delete job seed -n webshop-uc2` en `kubectl apply -f 35-seed-job.yaml`
- Frontend werkt, maar "API niet bereikbaar"? Test vanuit een frontend-pod: `kubectl exec deploy/frontend -- wget -qO- -T 3 http://api:9898/api/info` en kijk naar de NetworkPolicies
</details>

<details>
<summary>Hint 3 (bijna het antwoord)</summary>

- `10-api.yaml`: de Service selecteert ook op `tier: api`, maar de pods hebben `tier: backend`
- `20-frontend.yaml`: `targetPort: 80`, maar nginx-unprivileged luistert op 8080
- `30-db.yaml`: StorageClass `premium-fast` bestaat niet op AKS (wel bijvoorbeeld `managed-csi` of `managed-csi-premium`). Let op: `storageClassName` van een PVC kun je niet wijzigen. Schaal de Deployment `db` naar 0 (anders blijft de PVC op `Terminating` staan), verwijder de PVC en pas het bestand opnieuw toe
- `60-networkpolicy.yaml`: `api-from-frontend` staat poort 8080 toe in plaats van 9898
</details>

## Controle

```bash
cd ~/k8s-learnings/avond-1 && ./check.sh 09
```

## Nabespreking (5 min, plenair)

- Welke fout vonden jullie het eerst, en met welk commando?
- Welke fout had `--dry-run=server` al kunnen vinden? Welke niet, en waarom niet?
- Hoe had het ontwikkelteam deze fouten kunnen voorkomen? (Denk vooruit aan avond 3: Helm, `helm lint`, CI en GitOps.)

## Extra uitdaging

- Maak een **plattegrond** van de namespace (usecase 1): teken alle objecten en hoe verkeer en data lopen. Gebruik alleen `kubectl`-uitvoer, niet de YAML-bestanden.
- Breek in tweetallen elkaars Webshop met **één** fout naar keuze (in de namespace `webshop`) en laat de ander hem binnen 5 minuten vinden.

Opruimen na afloop: `kubectl delete namespace webshop-uc2`. Daarmee verdwijnen ook de Gateway, het tweede publieke IP en de disk.

[Uitwerking](../uitwerkingen/09-usecase2-break-fix.md) (na de nabespreking)
