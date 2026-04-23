resource "google_compute_global_address" "livemenu_ip" {
  name       = "livemenu-lb-ip"
  ip_version = "IPV4"
  depends_on = [google_project_service.apis]
}

resource "google_compute_managed_ssl_certificate" "livemenu_cert" {
  name = "livemenu-ssl-cert"

  managed {
    domains = [
      "${var.domain_frontend}.",
      "${var.domain_api}.",
      "${var.domain_keycloak}.",
    ]
  }

  depends_on = [google_project_service.apis]
}

resource "google_compute_region_network_endpoint_group" "frontend_neg" {
  name                  = "livemenu-frontend-neg"
  network_endpoint_type = "SERVERLESS"
  region                = var.region

  cloud_run {
    service = google_cloud_run_v2_service.frontend.name
  }
}

resource "google_compute_region_network_endpoint_group" "backend_neg" {
  name                  = "livemenu-backend-neg"
  network_endpoint_type = "SERVERLESS"
  region                = var.region

  cloud_run {
    service = google_cloud_run_v2_service.backend.name
  }
}

resource "google_compute_region_network_endpoint_group" "keycloak_neg" {
  name                  = "livemenu-keycloak-neg"
  network_endpoint_type = "SERVERLESS"
  region                = var.region

  cloud_run {
    service = google_cloud_run_v2_service.keycloak.name
  }
}

resource "google_compute_security_policy" "livemenu_waf" {
  name        = "livemenu-waf"
  description = "WAF LiveMenu: OWASP Top 10 + Rate Limiting (Entrega 2)"

  rule {
    action   = "allow"
    priority = 2147483647
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
    description = "Regla por defecto — allow"
  }

  rule {
    action   = "throttle"
    priority = 1000
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
    rate_limit_options {
      rate_limit_threshold {
        count        = 100
        interval_sec = 60
      }
      conform_action = "allow"
      exceed_action  = "deny(429)"
      enforce_on_key = "IP"
    }
    description = "Rate limiting: 100 req/min por IP"
  }

  rule {
    action   = "deny(403)"
    priority = 100
    match {
      expr {
        expression = "evaluatePreconfiguredExpr('xss-stable')"
      }
    }
    description = "OWASP A03 — Cross-Site Scripting (XSS)"
  }

  rule {
    action   = "deny(403)"
    priority = 101
    match {
      expr {
        expression = "evaluatePreconfiguredExpr('sqli-stable')"
      }
    }
    description = "OWASP A03 — SQL Injection"
  }

  rule {
    action   = "deny(403)"
    priority = 102
    match {
      expr {
        expression = "evaluatePreconfiguredExpr('lfi-stable')"
      }
    }
    description = "OWASP A05 — Local File Inclusion"
  }

  rule {
    action   = "deny(403)"
    priority = 103
    match {
      expr {
        expression = "evaluatePreconfiguredExpr('rfi-stable')"
      }
    }
    description = "Remote File Inclusion"
  }

  rule {
    action   = "deny(403)"
    priority = 104
    match {
      expr {
        expression = "evaluatePreconfiguredExpr('rce-stable')"
      }
    }
    description = "OWASP A03 — Remote Code Execution"
  }

  rule {
    action   = "deny(403)"
    priority = 105
    match {
      expr {
        expression = "evaluatePreconfiguredExpr('scannerdetection-stable')"
      }
    }
    description = "Detección de scanners automatizados"
  }

  rule {
    action   = "deny(403)"
    priority = 106
    match {
      expr {
        expression = "evaluatePreconfiguredExpr('protocolattack-stable')"
      }
    }
    description = "OWASP A06 — Ataques de protocolo HTTP"
  }

  rule {
    action   = "deny(403)"
    priority = 107
    match {
      expr {
        expression = "evaluatePreconfiguredExpr('sessionfixation-stable')"
      }
    }
    description = "OWASP A07 — Session Fixation"
  }

  depends_on = [google_project_service.apis]
}

resource "google_compute_backend_service" "frontend_backend" {
  name                  = "livemenu-frontend-bs"
  protocol              = "HTTPS"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  security_policy       = google_compute_security_policy.livemenu_waf.id

  backend {
    group = google_compute_region_network_endpoint_group.frontend_neg.id
  }
}

resource "google_compute_security_policy" "api_waf" {
  name        = "livemenu-api-waf"
  description = "WAF REST API: OWASP Top 10 activo en URL params y headers. Bodies JSON/multipart excluidos de las reglas que generan falsos positivos; esa capa la cubre Hibernate (queries parametrizadas) + validación en ImageResource."

  rule {
    action   = "allow"
    priority = 2147483647
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
    description = "Regla por defecto — allow"
  }

  rule {
    action   = "throttle"
    priority = 1000
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
    rate_limit_options {
      rate_limit_threshold {
        count        = 100
        interval_sec = 60
      }
      conform_action = "allow"
      exceed_action  = "deny(429)"
      enforce_on_key = "IP"
    }
    description = "Rate limiting: 100 req/min por IP"
  }

  # OWASP A03 — XSS
  # Excluye JSON y multipart: el body de la API es JSON legítimo; XSS en frontend cubierto por CSP.
  rule {
    action   = "deny(403)"
    priority = 100
    match {
      expr {
        expression = "evaluatePreconfiguredExpr('xss-stable') && !request.headers['content-type'].contains('application/json') && !request.headers['content-type'].contains('multipart/')"
      }
    }
    description = "OWASP A03 — XSS (activo en URL params; excluye JSON y multipart body)"
  }

  # sqli-stable eliminado: libinjection (CRS 942100) genera falsos positivos en query params
  # con formato UUID (ej: ?categoryId=b2aba5c5-ab37-...). libinjection interpreta la resta
  # implícita en guiones de UUID como aritmética SQL. Compensación: Hibernate usa
  # queries parametrizadas en todos los accesos a BD.

  # OWASP A05 — LFI
  # Excluye multipart: el campo filename= en file uploads dispara CRS 930100 (falso positivo).
  rule {
    action   = "deny(403)"
    priority = 102
    match {
      expr {
        expression = "evaluatePreconfiguredExpr('lfi-stable') && !request.headers['content-type'].contains('multipart/')"
      }
    }
    description = "OWASP A05 — LFI (excluye multipart/form-data; filename validado en ImageResource)"
  }

  # RFI
  # Excluye multipart: el campo name=\"file\" dispara CRS 931110 (falso positivo).
  rule {
    action   = "deny(403)"
    priority = 103
    match {
      expr {
        expression = "evaluatePreconfiguredExpr('rfi-stable') && !request.headers['content-type'].contains('multipart/')"
      }
    }
    description = "RFI (excluye multipart/form-data)"
  }

  # OWASP A03 — RCE / Template Injection
  # Excluye JSON y multipart: el objeto {} de JSON dispara CRS rce-stable (falso positivo).
  rule {
    action   = "deny(403)"
    priority = 104
    match {
      expr {
        expression = "evaluatePreconfiguredExpr('rce-stable') && !request.headers['content-type'].contains('application/json') && !request.headers['content-type'].contains('multipart/')"
      }
    }
    description = "OWASP A03 — RCE/Template Injection (activo en URL params; excluye JSON y multipart body)"
  }

  # OWASP A07 — Session Fixation
  # Seguro para la API REST: no usa session IDs en URL; los tokens son Bearer en headers.
  rule {
    action   = "deny(403)"
    priority = 107
    match {
      expr {
        expression = "evaluatePreconfiguredExpr('sessionfixation-stable')"
      }
    }
    description = "OWASP A07 — Session Fixation"
  }

  depends_on = [google_project_service.apis]
}

resource "google_compute_backend_service" "api_backend" {
  name                  = "livemenu-api-bs"
  protocol              = "HTTPS"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  security_policy       = google_compute_security_policy.api_waf.id

  backend {
    group = google_compute_region_network_endpoint_group.backend_neg.id
  }
}

resource "google_compute_security_policy" "keycloak_waf" {
  name        = "livemenu-keycloak-waf"
  description = "WAF para Keycloak: solo rate limiting. OWASP desactivado — falsos positivos en flujo OIDC (state, AUTH_SESSION_ID, redirect_uri)."

  rule {
    action   = "allow"
    priority = 2147483647
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
    description = "Regla por defecto — allow"
  }

  rule {
    action   = "throttle"
    priority = 1000
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
    rate_limit_options {
      rate_limit_threshold {
        count        = 100
        interval_sec = 60
      }
      conform_action = "allow"
      exceed_action  = "deny(429)"
      enforce_on_key = "IP"
    }
    description = "Rate limiting: 100 req/min por IP"
  }

  depends_on = [google_project_service.apis]
}

resource "google_compute_backend_service" "keycloak_backend" {
  name                  = "livemenu-keycloak-bs"
  protocol              = "HTTPS"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  security_policy       = google_compute_security_policy.keycloak_waf.id

  backend {
    group = google_compute_region_network_endpoint_group.keycloak_neg.id
  }
}

resource "google_compute_url_map" "livemenu_url_map" {
  name            = "livemenu-url-map"
  default_service = google_compute_backend_service.frontend_backend.id

  host_rule {
    hosts        = [var.domain_frontend, "www.${var.domain_frontend}"]
    path_matcher = "frontend-paths"
  }

  host_rule {
    hosts        = [var.domain_api]
    path_matcher = "api-paths"
  }

  host_rule {
    hosts        = [var.domain_keycloak]
    path_matcher = "keycloak-paths"
  }

  path_matcher {
    name            = "frontend-paths"
    default_service = google_compute_backend_service.frontend_backend.id
  }

  path_matcher {
    name            = "api-paths"
    default_service = google_compute_backend_service.api_backend.id
  }

  path_matcher {
    name            = "keycloak-paths"
    default_service = google_compute_backend_service.keycloak_backend.id
  }
}

resource "google_compute_url_map" "http_redirect" {
  name = "livemenu-http-redirect"

  default_url_redirect {
    https_redirect         = true
    redirect_response_code = "MOVED_PERMANENTLY_DEFAULT"
    strip_query            = false
  }
}

resource "google_compute_target_https_proxy" "livemenu_https_proxy" {
  name             = "livemenu-https-proxy"
  url_map          = google_compute_url_map.livemenu_url_map.id
  ssl_certificates = [google_compute_managed_ssl_certificate.livemenu_cert.id]
}

resource "google_compute_target_http_proxy" "livemenu_http_proxy" {
  name    = "livemenu-http-proxy"
  url_map = google_compute_url_map.http_redirect.id
}

resource "google_compute_global_forwarding_rule" "livemenu_https" {
  name                  = "livemenu-https-rule"
  target                = google_compute_target_https_proxy.livemenu_https_proxy.id
  port_range            = "443"
  ip_address            = google_compute_global_address.livemenu_ip.address
  load_balancing_scheme = "EXTERNAL_MANAGED"
}

resource "google_compute_global_forwarding_rule" "livemenu_http" {
  name                  = "livemenu-http-rule"
  target                = google_compute_target_http_proxy.livemenu_http_proxy.id
  port_range            = "80"
  ip_address            = google_compute_global_address.livemenu_ip.address
  load_balancing_scheme = "EXTERNAL_MANAGED"
}
