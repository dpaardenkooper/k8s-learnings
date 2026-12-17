# Uitwerking lab 01: Zelf een Pod bouwen

## Denkvraag: de vier velden

Elk object heeft `apiVersion`, `kind`, `metadata` en `spec`. Kubernetes voegt zelf `status` toe: dat beschrijft de werkelijke toestand, `spec` de gewenste. Je schrijft `status` nooit zelf.

## Opdracht 1: pod.yaml

```yaml
apiVersion: v1                 # Pod zit in de core-groep, versie v1
kind: Pod                      # met hoofdletter
metadata:
  name: frontend               # uniek binnen de namespace
  namespace: webshop
  labels:                      # etiketten om pods later terug te vinden (Service, Deployment, NetworkPolicy)
    app: webshop-frontend
spec:
  containers:                  # een lijst: het streepje begint een nieuw item
  - name: nginx
    image: nginxinc/nginx-unprivileged:1.27-alpine
    ports:
    - containerPort: 8080      # een getal; vooral documentatie
```

Wat `kubectl run ... --dry-run=client -o yaml` extra genereert en je kunt weglaten: `creationTimestamp: null`, `resources: {}`, `status: {}`, en standaardwaarden zoals `dnsPolicy: ClusterFirst` en `restartPolicy: Always`.

Veelgemaakte fouten:

| Fout | Melding |
|---|---|
| Tabs in plaats van spaties | `error converting YAML to JSON: found character that cannot start any token` |
| `image` één spatie verder dan `name` | `error converting YAML to JSON: mapping values are not allowed` |
| `kind: pod` | `no matches for kind "pod" in version "v1"` |
| `containerPort: "8080"` | `cannot unmarshal string into Go struct field ... of type int32` |
| `- containerPort` zonder streepje | `cannot unmarshal object into ... of type []v1.ContainerPort` |

## Opdracht 2: onderzoeken

- `kubectl get pod frontend -o wide` toont node en pod-IP.
- `kubectl describe pod frontend` toont in de Events de stappen: `Scheduled`, `Pulling`, `Pulled`, `Created`, `Started`.
- `kubectl logs frontend` toont na de `wget` een access-logregel van nginx met het IP van de tijdelijke pod.

## Denkvraag: pod-IP

Een pod-IP is tijdelijk. Wordt de pod opnieuw gemaakt, dan krijgt hij een nieuw IP. Daarom praat je nooit rechtstreeks met een pod-IP, maar via een Service (lab 04).

## Denkvraag: waarom komt de pod niet terug?

Een losse pod heeft geen *controller* die erop let. Niemand zorgt dat er weer een komt. Een Deployment (lab 02) doet dat wel, via een ReplicaSet.

## Extra: de drie fouten in kapot-pod.yaml

| Regel | Fout | Goed |
|---|---|---|
| `kind: pod` | Hoofdlettergevoelig | `kind: Pod` |
| `containerPort: "9898"` | Tekst in plaats van een getal | `containerPort: 9898` |
| `   resources:` | 3 spaties, hoort bij de container (4 spaties) | `    resources:` |

`--dry-run=server` vindt ze één voor één: eerst de YAML-fout (inspringing), daarna de onbekende `kind`, daarna het type van `containerPort`. Draai na elke fix opnieuw.

## Extra: eigen image

`ImagePullBackOff` bij het eigen image betekent dat het cluster geen pull-rechten op de registry heeft. Oplossing: `az aks update -g $RG -n $CLUSTER --attach-acr $ACR` en de pod opnieuw maken.
