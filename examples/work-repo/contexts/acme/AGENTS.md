# acme (made-up company)

- **Stack:** Kubernetes on AWS, PostgreSQL inside the cluster for `staging`.
- **Account:** `111122223333` (staging). **Cluster context:** `acme-staging`.
- **Hosts:** under `example.com`.
- **People:** Alice owns the platform and applies every change.
- **Rules:** agents only read the cluster, through `ro`. A person applies, deletes and runs jobs.
