project_id      = "my-gcp-project"
region          = "asia-south1"
service_name    = "api"
container_image = "asia-south1-docker.pkg.dev/my-gcp-project/api/api:v1"
domain          = "api.example.com"
# pass mongo_uri via -var or env var TF_VAR_mongo_uri, not in this file
