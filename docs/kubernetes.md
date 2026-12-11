# Session 4: Docker and Kubernetes

**Platform note:** I first ran this workshop on minikube in Cloud Shell while my GCP billing was being sorted out (image built inside minikube as `generator:v1`). Once billing was linked, I redid it on GKE (cluster `freight`, europe-west3-a) with the image from Artifact Registry. The GKE output is in the last section, "GKE run". The minikube sections and stretch tasks are kept because the kubectl steps and results are the same.

## kubectl get pods -o wide (minikube)
~~~
NAME                        READY   STATUS    RESTARTS   AGE    IP            NODE       NOMINATED NODE   READINESS GATES
generator-5cb89966b4-7grd5  1/1     Running   0          2m4s   10.244.0.8    minikube   <none>           <none>
~~~

## kubectl rollout history deployment/generator (minikube)
~~~
deployment.apps/generator
REVISION  CHANGE-CAUSE
2         <none>
3         <none>

~~~

## What happened when I deleted the pod
When I deleted the generator pod, Kubernetes immediately created a new pod with a different name. The Deployment declares that 1 replica should always run, and its controller constantly compares the desired state with the actual state. When the pod disappeared, the actual count dropped to 0, so it started a replacement. This is self-healing: I describe the desired state, and Kubernetes keeps it true.

## Rollout and rollback
Changing MODE to air and RATE to 5 created revision 2 with a rolling update (the new pod started before the old one was terminated). kubectl rollout undo brought back the original settings as revision 3. I then restored the YAML file so the committed file matches the running state.

## Stretch tasks

### Batch Job and where its files go
The Job generator-batch completed (1/1) and logged: "Wrote 7 days to /data/: 3192 rates, 284 schedules, 259 bookings". /data is an emptyDir volume, which lives only as long as the pod. Once the Job's pod finished, the files were gone. To keep them, the Job should write to a PersistentVolume or Cloud Storage.

### Nonexistent image tag (v2)
kubectl set image deployment/generator generator=generator:v2 created a new pod stuck in ErrImagePull / ImagePullBackOff ("repository does not exist or may require docker login"). The old pod kept running, because the rolling update only removes old pods once new ones are ready. kubectl rollout undo fixed it.

### OOMKilled
With requests and limits set to 8Mi, the container was killed by the kernel: Last State Terminated, Reason OOMKilled, Exit Code 137, and it restarted repeatedly. Unlike the v2 case, the old pod was replaced, because the new pod briefly started before running out of memory and there is no readiness probe. kubectl rollout undo restored the original 64Mi/128Mi values. Lesson: limits that are too low crash the app, and a readiness probe would have protected the running version.

### Standard or Autopilot?
For this course I would choose GKE Standard. We run one small zonal cluster for the whole semester and scale it to 0 nodes between sessions, so no node is paid while idle. The cluster fee ($0.10 an hour, about $73 a month) is still paid with no free tier, which is one reason my design drops GKE. Session 5 adds Kafka, which needs stable nodes and persistent disks that we control. Autopilot would remove node management and bill per pod request, which suits many small or bursty workloads, but it gives less control over node size and is not the best fit for a long-running stateful system like Kafka.

## GKE run (cluster freight, europe-west3-a)

```
NAME                         READY   STATUS    RESTARTS   AGE   IP          NODE                             NOMINATED NODE   READINESS GATES
generator-6f75ff848d-hvqc9   1/1     Running   0          42s   10.8.0.20   gke-freight-main-de4dd529-2238   <none>           <none>

deployment.apps/generator 
REVISION  CHANGE-CAUSE
1         <none>
3         <none>
4         <none>

```

When I deleted the pod, the Deployment immediately created a new pod with a new name. The Deployment declares one replica; when the actual state dropped to zero, the controller noticed the difference and created a replacement. Kubernetes keeps comparing desired state with actual state and fixes the gap.
