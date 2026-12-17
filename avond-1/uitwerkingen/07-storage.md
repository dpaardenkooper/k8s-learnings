# Uitwerking lab 07: Storage

## Denkvraag: waarom niet in de container of een emptyDir?

- Het bestandssysteem van een container is weg zodra de container wordt vervangen (nieuwe versie, crash met nieuwe pod, node weg).
- Een `emptyDir` overleeft een herstart van de **container**, maar verdwijnt met de **pod**. Een Deployment vervangt pods bij elke update, drain of node-storing.
- Een PersistentVolume leeft los van de pod. Op AKS is dat een Azure Disk die met de pod mee verhuist naar een andere node.

## Denkvraag: PVC Pending bij WaitForFirstConsumer

`Pending` is hier **geen fout**. `kubectl describe pvc db-data` zegt: `waiting for first consumer to be created before binding`. Azure maakt de disk pas als er een pod is die hem gebruikt. Dan weet de scheduler op welke node (en in welke availability zone) de pod komt, en kan de disk in dezelfde zone worden gemaakt. Een disk in zone 1 kan niet aan een node in zone 2 hangen.

## Opdracht 1: managed-csi

| Veld | Waarde | Betekenis |
|---|---|---|
| provisioner | `disk.csi.azure.com` | De Azure Disk CSI-driver maakt de disks |
| reclaimPolicy | `Delete` | PVC verwijderen = PV **en** de Azure Disk verwijderen. Data weg |
| volumeBindingMode | `WaitForFirstConsumer` | Disk pas maken als er een pod is |
| allowVolumeExpansion | `true` | Je kunt de PVC later vergroten |

## Opdracht 2: pvc.yaml

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: db-data
  namespace: webshop
spec:
  accessModes:
  - ReadWriteOnce
  storageClassName: managed-csi
  resources:
    requests:
      storage: 5Gi
```

## Opdracht 3 tot 5

Na `kubectl apply -f db.yaml` gaat de PVC naar `Bound`, er verschijnt een PV met een naam als `pvc-<uid>` en in de node resource group een disk met dezelfde naam. Na het verwijderen van de pod zijn de 25 bestellingen er nog. Landt de nieuwe pod op een andere node, dan duurt het opstarten langer: Azure moet de disk eerst loskoppelen en aan de nieuwe node hangen (`Multi-Attach error` in de Events is dan tijdelijk normaal).

Opnieuw seeden zonder de oude Job te verwijderen geeft `field is immutable` of doet niets. Daarom eerst `kubectl delete job seed`.

## Extra uitdaging

- `Recreate` in plaats van `RollingUpdate`: bij een rolling update start de nieuwe pod voordat de oude stopt. Met een ReadWriteOnce-disk op een andere node blijft de nieuwe pod hangen op `Multi-Attach error`, en wacht de rollout eeuwig. Bovendien wil je nooit twee PostgreSQL-processen op dezelfde datamap.
- Vergroten kan (`allowVolumeExpansion: true`), verkleinen niet.
- Schaal je `db` naar 3 replicas, dan proberen 3 pods dezelfde RWO-disk te gebruiken. Een **StatefulSet** met `volumeClaimTemplates` geeft elke replica een eigen PVC en een vaste naam (`db-0`, `db-1`). Replicatie tussen die databases moet je nog steeds zelf regelen, bijvoorbeeld met een operator zoals CloudNativePG.
- `azurefile-csi` met `ReadWriteMany` is een SMB-share die meerdere pods tegelijk kunnen mounten. Handig voor gedeelde uploads, niet voor een database: trager, en databases verwachten exclusieve toegang en lokale bestandssysteem-semantiek.
