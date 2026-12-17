# Uitwerking lab 01: YAML lezen en een pod starten

## Denkvraag: de vier velden

Elk object heeft `apiVersion`, `kind`, `metadata` en `spec`. Kubernetes voegt zelf `status` toe: dat beschrijft de werkelijke toestand, `spec` de gewenste. Je schrijft `status` nooit zelf.

## Opdracht 1: de gegenereerde YAML verklaard

```yaml
apiVersion: v1                 # API-groep en versie: Pod zit in de core-groep, versie v1
kind: Pod                      # soort object
metadata:
  creationTimestamp: null      # kan weg: vult Kubernetes zelf in
  labels:                      # sleutel/waarde-paren om objecten te groeperen en te selecteren
    app: webshop-api
    tier: backend
  name: api                    # uniek binnen de namespace
spec:
  containers:                  # een lijst: het streepje begint een nieuw item
  - image: ghcr.io/stefanprodan/podinfo:6.16.0
    name: api
    ports:
    - containerPort: 9898      # documentatie: op welke poort luistert de container
    resources: {}              # kan weg: lege map
  dnsPolicy: ClusterFirst      # standaardwaarde, kan weg
  restartPolicy: Always        # standaardwaarde, kan weg
status: {}                     # kan weg: Kubernetes vult status zelf
```

Antwoorden:
1. Weg kunnen: `creationTimestamp: null`, `resources: {}`, `status: {}`, en de standaardwaarden `dnsPolicy` en `restartPolicy`.
2. **Labels** zijn etiketten op een object. Een **selector** is een zoekopdracht op labels. Een Service (lab 04), Deployment (lab 02) en NetworkPolicy (lab 06) vinden hun pods via een selector.
3. `containers` is een **lijst** (een pod kan meerdere containers hebben). Elk item in een YAML-lijst begint met `- `.

## Denkvraag: pod-IP

Een pod-IP is tijdelijk. Wordt de pod opnieuw gemaakt, dan krijgt hij een nieuw IP. Daarom praat je nooit rechtstreeks met een pod-IP, maar via een Service (lab 04).

## Opdracht 3: de drie fouten in kapot-pod.yaml

| Regel | Fout | Goed |
|---|---|---|
| `kind: pod` | Hoofdlettergevoelig | `kind: Pod` |
| `containerPort: "9898"` | Tekst in plaats van een getal | `containerPort: 9898` |
| `   resources:` | 3 spaties, hoort bij de container (4 spaties) | `    resources:` |

`--dry-run=server` vindt ze één voor één: eerst de YAML-fout (inspringing), daarna de onbekende `kind`, daarna het type van `containerPort`. Leer cursisten dus om na elke fix opnieuw te draaien.

## Extra uitdaging

- `ImagePullBackOff` bij het eigen image: het cluster heeft geen pull-rechten op de registry. Oplossing: `az aks update -g $RG -n $CLUSTER --attach-acr $ACR`, daarna de pod opnieuw maken.
- In `kubectl get pod api -o yaml` zie je onder andere `uid`, `resourceVersion`, `nodeName`, `serviceAccountName`, een gemounte token (`kube-api-access-...`), `tolerations` voor `not-ready` en `unreachable`, en onder `status` de `podIP`, `conditions` en `containerStatuses`.
