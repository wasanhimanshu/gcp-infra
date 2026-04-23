output "load_balancer_ip" {
  description = "Point your DNS A record at this IP"
  value       = google_compute_global_address.lb_ip.address
}

output "cloud_run_url" {
  description = "Direct Cloud Run URL (internal-LB ingress only)"
  value       = google_cloud_run_v2_service.api.uri
}

output "run_service_account" {
  description = "Service account used by Cloud Run"
  value       = google_service_account.run_sa.email
}
