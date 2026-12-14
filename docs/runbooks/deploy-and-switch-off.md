# Run v1: deploy it from scratch, and switch it off

The workshop platform (v1) in project `thematic-fort-515117-a6`, region europe-west3. Paths are from the repo root.

## Deploy it from scratch
In Cloud Shell, with Terraform 1.9.8 in `~/bin`. In every Terraform folder, copy `terraform.tfvars.example` to `terraform.tfvars`, fill in `project_id` and the other values in it, then run `terraform init && terraform apply`.

1. `gcloud config set project <project-id>` (Cloud Shell resets to "My First Project").
2. **Storage:** `sessions/01-.../starter` (raw bucket), then `sessions/02-.../starter` (BigQuery dataset `freight`) and `./load.sh` (bookings, rates, schedules).
3. **GKE:** `sessions/04-docker-and-kubernetes-on-gke/starter` (cluster `freight`, node pool, Artifact Registry). Then `$(terraform output -raw get_credentials)`. Build the generator image with `gcloud builds submit --tag europe-west3-docker.pkg.dev/<project-id>/freight/generator:v2 event-generator` (`docker push` fails from Cloud Shell).
4. **Kafka:** in `sessions/05-kafka-on-gke/starter`, run `./install-strimzi.sh`, then `kubectl apply -f kafka/kafka-cluster.yaml` and wait with `kubectl -n kafka wait kafka/freight --for=condition=Ready --timeout=600s`. Then apply `kafka/topic-ocean-events.yaml`, `kafka/client.yaml` and `kafka/producer.yaml`.
5. **Air events:** `sessions/06-pub-sub-and-app-engine/starter` (Pub/Sub topic and subscriptions, BigQuery subscription), then `gcloud app deploy --quiet` in `app/`.
6. **Speed layer:** `sessions/07-dataflow/starter`, then `kafka/open-kafka-to-vpc.sh`. In `pipeline/`, run `source ~/beam/bin/activate` and `./run-on-dataflow.sh`.
7. **Batch layer:** `sessions/08-spark-on-dataproc/starter`, then create the `freight-spark` cluster (`gcloud dataproc clusters create freight-spark --region europe-west3 --single-node ... --max-idle 30m`, full command in the session 8 workshop) and run `./run-batch.sh`.
8. **Monitoring and budget:** `sessions/10-production-readiness-and-project-lab/starter` (alert, dashboard, budget). Set `monthly_budget = 90`, Nordic Home's budget since 11 December; mine was deployed at $45, which now warns at half the budget. Fill in `alert_email` and `billing_account`.

**Not in Terraform yet:** the extra IAM roles I granted my own account in the console (container.admin, pubsub.admin, bigquery.admin, dataflow.admin, storage.admin, appengine.appCreator, Service Usage and Cloud Build roles), linking the billing account, the container images, the Kubernetes and Kafka objects (applied with `kubectl`), the App Engine deploy, and the Dataflow and Dataproc jobs (started by scripts). The images and jobs are runtime steps, not infrastructure. The IAM roles should move into Terraform next.

## Switch it off
1. Drain or cancel Dataflow: `gcloud dataflow jobs list --region europe-west3 --status=active`, then `gcloud dataflow jobs cancel <id> --region europe-west3` (cancel stops billing at once).
2. Delete the Dataproc cluster: `gcloud dataproc clusters delete freight-spark --region europe-west3 --quiet`.
3. Scale GKE to zero: `kubectl -n kafka delete pod kafka-client --ignore-not-found`, then in `sessions/04-.../starter` run `terraform apply -var node_count=0`. The cluster, disks and Kafka data stay. To wake it: `terraform apply`, then if the Kafka brokers don't come back, `kubectl -n kafka rollout restart deploy/strimzi-cluster-operator`.
4. Check that all three lists are empty: `gcloud dataflow jobs list --region europe-west3 --status=active; gcloud dataproc clusters list --region europe-west3; gcloud compute instances list`.

CI (`.github/workflows/ci.yml`) checks Terraform formatting and validation and the Python tests on every push and pull request.
