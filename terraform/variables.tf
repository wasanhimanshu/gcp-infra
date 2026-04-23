variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "region" {
  description = "Primary GCP region"
  type        = string
  default     = "asia-south1"
}

variable "service_name" {
  description = "Cloud Run service name"
  type        = string
  default     = "api"
}

variable "container_image" {
  description = "Container image URL (Artifact Registry)"
  type        = string
}

variable "mongo_uri" {
  description = "MongoDB Atlas connection string (stored in Secret Manager)"
  type        = string
  sensitive   = true
}

variable "domain" {
  description = "Public domain for the HTTPS load balancer"
  type        = string
}
