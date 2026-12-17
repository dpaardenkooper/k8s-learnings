# Lab 08: Scaling

| | |
|---|---|
| **Tijd** | 15 minuten |
| **Doel** | Je schaalt de API handmatig en automatisch met een HorizontalPodAutoscaler, en ziet de rol van resource requests daarbij |
| **CKA-domein** | Workloads & Scheduling |
| **Startsituatie** | De complete Webshop met PVC. Achterstand? `./setup.sh 08` |

## Achtergrond in het kort

- **requests**: wat de scheduler reserveert op een node. Een pod die niet past, blijft `Pending`.
- **limits**: het plafond. Boven het CPU-limit wordt een container afgeremd (*throttled*), boven het geheugenlimit gestopt (`OOMKilled`).
- **HPA**: kijkt elke 15 seconden naar het gebruik (via metrics-server) en past `replicas` aan. Een CPU-doel van 50% betekent: 50% van de **request**, niet van de node.

> **Denkvraag vooraf**
> De API vraagt `cpu: 100m` aan. De HPA krijgt als doel 50% CPU, met minimaal 2 en maximaal 8 pods. Als de API-pods samen 600m CPU gebruiken, hoeveel replicas wil de HPA dan? (formule: `gewenst = ceil(huidig * gebruik / doel)`)

## Opdracht 1: Meten en handmatig schalen (3 min)

```bash
kubectl top nodes
kubectl top pods
kubectl describe node $(kubectl get nodes -o name | head -1) | grep -A8 "Allocated resources"
```

Schaal de API handmatig naar 5 replicas en weer terug naar 3:

```bash
kubectl scale deployment api --replicas=5
kubectl get pods -l app=webshop-api -o wide
kubectl scale deployment api --replicas=3
```

## Opdracht 2: HPA maken (3 min)

Maak een HorizontalPodAutoscaler voor de Deployment `api`: minimaal 2, maximaal 8 replicas, doel 50% CPU.

```bash
kubectl autoscale deployment api --min=2 --max=8 --cpu=50%
kubectl get hpa api
kubectl describe hpa api
```

> Staat er bij TARGETS `<unknown>/50%`? Wacht een minuut: metrics-server heeft even nodig. Blijft het `<unknown>`, controleer dan of de API-pods `resources.requests.cpu` hebben.

## Opdracht 3: Belasting erop (6 min)

De load generator staat klaar in [`loadgen.yaml`](loadgen.yaml). Hij heeft het label `role: loadtest`.

```bash
cd ~/k8s-learnings/avond-1/08-scaling
kubectl apply -f loadgen.yaml
```

> **Denkvraag:** kijk naar de NetworkPolicies uit lab 06. Komt het verkeer van de load generator bij de API aan?

Maak een NetworkPolicy `api-from-loadtest` die pods met `role: loadtest` toegang geeft tot de API op poort 9898. Kijk daarna mee in een tweede Cloud Shell-tab:

```bash
kubectl get hpa api -w
```

En in je eerste tab:

```bash
watch -n 5 kubectl top pods -l app=webshop-api
```

Na 1 tot 3 minuten zie je het aantal replicas oplopen. Klopt het aantal met de formule uit de denkvraag?

## Opdracht 4: Afschalen (3 min)

Haal de belasting weg en kijk wat de HPA doet:

```bash
kubectl scale deployment loadgen --replicas=0
kubectl get hpa api -w
```

> **Denkvraag:** opschalen ging binnen een minuut of twee. Afschalen duurt standaard 5 minuten. Waarom zou Kubernetes dat zo doen? (tip: `kubectl explain hpa.spec.behavior.scaleDown.stabilizationWindowSeconds`)

Ruim de load generator op als je klaar bent: `kubectl delete -f loadgen.yaml`.

<details>
<summary>Hint 1</summary>

Gaat het aantal replicas niet omhoog? Kijk of de load generator de API bereikt: `kubectl logs deploy/loadgen | head`. Zie je `download timed out`, dan houdt een NetworkPolicy het verkeer tegen.
</details>

<details>
<summary>Hint 2</summary>

Je kunt `api-from-loadtest` als aparte policy maken: policies tellen bij elkaar op. Kopieer `api-from-frontend` uit [`../webshop/60-networkpolicy.yaml`](../webshop/60-networkpolicy.yaml) en pas naam en `podSelector` onder `from` aan.
</details>

<details>
<summary>Hint 3</summary>

Blijven er pods `Pending`? Dan passen ze niet meer op de nodes. Kijk met `kubectl describe pod <naam>` naar de Events (`Insufficient cpu`). Dat is precies het moment waarop een *cluster autoscaler* een node zou toevoegen.
</details>

## Controle

```bash
cd ~/k8s-learnings/avond-1 && ./check.sh 08
```

## Extra uitdaging

- Zet het HPA-object om naar YAML met `kubectl get hpa api -o yaml > hpa.yaml` en voeg een `behavior`-blok toe zodat de API binnen 60 seconden afschaalt. Test het.
- Wat gebeurt er als je de Deployment `api` opnieuw toepast met `replicas: 3` in de YAML terwijl de HPA er 6 wil? Wie wint, en hoe voorkom je dat gevecht? (tip: laat `replicas` weg uit je manifest)
- Zet de cluster autoscaler aan op je node pool (`az aks update -g $RG -n $CLUSTER --enable-cluster-autoscaler --min-count 3 --max-count 4`) en zet `--max=15` op de HPA. Zie je een vierde node verschijnen? Denk aan de kosten en zet hem daarna weer uit met `--disable-cluster-autoscaler`.

[Uitwerking](../uitwerkingen/08-scaling.md) (na de nabespreking)
