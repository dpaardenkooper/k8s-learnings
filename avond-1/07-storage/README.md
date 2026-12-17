# Lab 07: Storage

| | |
|---|---|
| **Tijd** | 15 minuten |
| **Doel** | Je geeft PostgreSQL een PersistentVolumeClaim op een Azure Disk, vult de database en bewijst dat de data een herstart overleeft |
| **CKA-domein** | Storage |
| **Startsituatie** | De Webshop zonder database, met de Secret `db`, de (gefaalde) seed-Job en NetworkPolicies. Achterstand? `./setup.sh 07` |

## Achtergrond in het kort

| Object | Wat is het | Wie maakt het |
|---|---|---|
| `StorageClass` | Een "soort" opslag (bijvoorbeeld Azure Disk Standard SSD) plus de CSI-driver die hem maakt | Clusterbeheerder (AKS levert er een paar mee) |
| `PersistentVolumeClaim` (PVC) | Een aanvraag: "ik wil 5Gi, ReadWriteOnce, van deze StorageClass" | Applicatieteam |
| `PersistentVolume` (PV) | Het echte stuk opslag, gekoppeld aan de PVC | De CSI-driver, automatisch (*dynamic provisioning*) |

> **Denkvraag vooraf**
> Waarom kun je de data van een database niet gewoon in de container zelf (of in een `emptyDir`) bewaren? En de StorageClass `managed-csi` heeft `volumeBindingMode: WaitForFirstConsumer`: wat verwacht je dat je PVC doet als er nog geen pod is die hem gebruikt?

## Opdracht 1: StorageClasses bekijken (2 min)

```bash
kubectl get storageclass
kubectl describe storageclass managed-csi
```

Zoek op:
1. Welke **provisioner** (CSI-driver) maakt de disks?
2. Wat is de **reclaimPolicy** (`Delete`), en wat betekent dat als je de PVC verwijdert?
3. Wat betekent **volumeBindingMode: WaitForFirstConsumer**?

## Opdracht 2: PVC maken (3 min)

Maak in namespace `webshop` een PersistentVolumeClaim `db-data`:
- StorageClass `managed-csi`
- access mode `ReadWriteOnce`
- 5Gi

```bash
cd ~/k8s-learnings/avond-1/07-storage
code pvc.yaml          # of: nano pvc.yaml
kubectl apply -f pvc.yaml
kubectl get pvc db-data
kubectl describe pvc db-data
```

Klopt de status met je antwoord op de denkvraag?

## Opdracht 3: De database starten (3 min)

De Deployment en Service voor PostgreSQL staan klaar in [`db.yaml`](db.yaml). Lees eerst hoe het volume `data` aan de PVC gekoppeld wordt, en pas hem dan toe:

```bash
kubectl apply -f db.yaml
kubectl get pvc,pv
kubectl get pods -l app=webshop-db -w      # Ctrl+C als hij Running en 1/1 is
kubectl describe pod -l app=webshop-db | grep -A5 -i volumes
```

## Opdracht 4: De database vullen (3 min)

Nu de database er is, draai je de echte seed-Job. Een Job die klaar is (ook als hij gefaald is), kun je niet nog een keer starten, dus verwijder je de oude eerst:

```bash
kubectl delete job seed --ignore-not-found
kubectl apply -f ../webshop/35-seed-job.yaml
kubectl wait --for=condition=complete job/seed --timeout=120s
kubectl logs job/seed
```

Werkt de rapportage nu ook? (De NetworkPolicy `db-from-batch` uit lab 06 laat pods met `tier: batch` toe.)

```bash
kubectl create job rapportage-db --from=cronjob/rapportage
kubectl logs job/rapportage-db -f
```

## Opdracht 5: Bewijzen dat de data blijft (4 min)

Tel de bestellingen. `kubectl exec` gaat niet via het netwerk, dus NetworkPolicies houden je hier niet tegen:

```bash
kubectl exec deploy/db -- psql -U webshop -d webshop -c "SELECT count(*) FROM bestellingen;"
kubectl get pod -l app=webshop-db -o wide
```

Verwijder de db-pod. De Deployment maakt direct een nieuwe, en de disk verhuist mee:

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
kubectl get pv -o custom-columns=PV:.metadata.name,RECLAIM:.spec.persistentVolumeReclaimPolicy,DISK:.spec.csi.volumeHandle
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

De eindstand staat in [`../webshop/30-db.yaml`](../webshop/30-db.yaml). `kubectl apply -f ../webshop/30-db.yaml` maakt de Secret, de PVC, de Deployment en de Service in één keer.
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
