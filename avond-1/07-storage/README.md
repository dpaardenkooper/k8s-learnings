# Lab 07: Storage

| | |
|---|---|
| **Tijd** | 15 minuten |
| **Doel** | Je ervaart waarom een `emptyDir` geen opslag voor een database is, en geeft PostgreSQL een PersistentVolumeClaim op een Azure Disk |
| **CKA-domein** | Storage |
| **Startsituatie** | De Webshop met database (emptyDir), seed-Job en NetworkPolicies. Achterstand? `./setup.sh 07` |

## Achtergrond in het kort

| Object | Wat is het | Wie maakt het |
|---|---|---|
| `StorageClass` | Een "soort" opslag (bijvoorbeeld Azure Disk Standard SSD) plus de CSI-driver die hem maakt | Clusterbeheerder (AKS levert er een paar mee) |
| `PersistentVolumeClaim` (PVC) | Een aanvraag: "ik wil 5Gi, ReadWriteOnce, van deze StorageClass" | Applicatieteam |
| `PersistentVolume` (PV) | Het echte stuk opslag, gekoppeld aan de PVC | De CSI-driver, automatisch (*dynamic provisioning*) |

> **Denkvraag vooraf**
> De database draait nu met een `emptyDir`. Wat gebeurt er met de 25 bestellingen als de db-pod wordt verwijderd? En als alleen de *container* herstart (bijvoorbeeld door een crash), maar de pod blijft bestaan?

## Opdracht 1: Data kwijt (3 min)

Tel de bestellingen. `kubectl exec` gaat niet via het netwerk, dus de NetworkPolicy uit lab 06 houdt je niet tegen:

```bash
kubectl exec deploy/db -- psql -U webshop -d webshop -c "SELECT count(*) FROM bestellingen;"
```

Verwijder de db-pod. De Deployment maakt direct een nieuwe:

```bash
kubectl delete pod -l app=webshop-db
kubectl wait --for=condition=Ready pod -l app=webshop-db --timeout=90s
kubectl exec deploy/db -- psql -U webshop -d webshop -c "SELECT count(*) FROM bestellingen;"
```

## Opdracht 2: StorageClasses bekijken (2 min)

```bash
kubectl get storageclass
kubectl describe storageclass managed-csi
```

Zoek op:
1. Welke **provisioner** (CSI-driver) maakt de disks?
2. Wat is de **reclaimPolicy**, en wat betekent dat als je de PVC verwijdert?
3. Wat betekent **volumeBindingMode: WaitForFirstConsumer**?

## Opdracht 3: PVC maken en koppelen (6 min)

Maak in namespace `webshop` een PersistentVolumeClaim `db-data`:
- StorageClass `managed-csi`
- access mode `ReadWriteOnce`
- 5Gi

```bash
cd ~/k8s-learnings/avond-1/07-storage
vi pvc.yaml
kubectl apply -f pvc.yaml
kubectl get pvc db-data
```

> **Denkvraag:** de PVC blijft op `Pending` staan. Is dat een fout? (kijk naar je antwoord bij opdracht 2, vraag 3, en naar `kubectl describe pvc db-data`)

Pas de Deployment `db` aan zodat het volume `data` de PVC gebruikt in plaats van de `emptyDir`:

```bash
kubectl edit deployment db
# vervang:   emptyDir: {}
# door:      persistentVolumeClaim:
#              claimName: db-data
```

Volg wat er gebeurt:

```bash
kubectl get pvc,pv
kubectl get pods -l app=webshop-db -w      # Ctrl+C als hij Running is
kubectl describe pod -l app=webshop-db | grep -A5 -i volumes
```

## Opdracht 4: Bewijzen dat de data blijft (4 min)

Vul de database opnieuw. Een Job die klaar is, kun je niet nog een keer starten, dus verwijder je hem eerst:

```bash
kubectl delete job seed --ignore-not-found
kubectl apply -f ../webshop/35-seed-job.yaml
kubectl wait --for=condition=complete job/seed --timeout=120s
kubectl exec deploy/db -- psql -U webshop -d webshop -c "SELECT count(*) FROM bestellingen;"
```

Verwijder de db-pod nog een keer en tel opnieuw. Op welke node draait de nieuwe pod? Is dat dezelfde node als eerst?

```bash
kubectl delete pod -l app=webshop-db
kubectl wait --for=condition=Ready pod -l app=webshop-db --timeout=180s
kubectl get pod -l app=webshop-db -o wide
kubectl exec deploy/db -- psql -U webshop -d webshop -c "SELECT count(*) FROM bestellingen;"
```

Bekijk de disk in Azure:

```bash
NODE_RG=$(az aks show -g $RG -n $CLUSTER --query nodeResourceGroup -o tsv)
az disk list -g $NODE_RG -o table
kubectl get pv -o custom-columns=PV:.metadata.name,DISK:.spec.csi.volumeHandle
```

<details>
<summary>Hint 1</summary>

Zoek op kubernetes.io naar "Configure a Pod to Use a PersistentVolume for Storage". Daar staat een PVC-voorbeeld dat je bijna letterlijk kunt overnemen. Vergeet `namespace: webshop` en `storageClassName` niet.
</details>

<details>
<summary>Hint 2</summary>

Bij `WaitForFirstConsumer` maakt Azure pas een disk als er een pod is die de PVC gebruikt. Dan weet Kubernetes in welke zone de pod draait, en maakt de disk in diezelfde zone.
</details>

<details>
<summary>Hint 3</summary>

De eindstand staat in [`../webshop/30-db.yaml`](../webshop/30-db.yaml). `kubectl apply -f ../webshop/30-db.yaml` maakt de PVC en past de Deployment in één keer aan.
</details>

## Controle

```bash
cd ~/k8s-learnings/avond-1 && ./check.sh 07
```

## Extra uitdaging

- De Deployment `db` heeft `strategy: Recreate`. Wat zou er gebeuren met `RollingUpdate` en een ReadWriteOnce-disk als de nieuwe pod op een andere node landt?
- Vergroot de PVC naar 10Gi met `kubectl patch pvc db-data -p '{"spec":{"resources":{"requests":{"storage":"10Gi"}}}}'`. Welk veld in de StorageClass maakt dit mogelijk? Kun je ook verkleinen?
- Waarom draai je een database liever als **StatefulSet** met `volumeClaimTemplates`? Wat gebeurt er als je de Deployment `db` naar 3 replicas schaalt?
- Maak een PVC met StorageClass `azurefile-csi` en access mode `ReadWriteMany`. Wanneer zou je dat gebruiken, en waarom niet voor PostgreSQL?

[Uitwerking](../uitwerkingen/07-storage.md) (na de nabespreking)
