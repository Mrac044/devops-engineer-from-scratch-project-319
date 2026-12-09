# Networks, security groups

resource "yandex_vpc_network" "k8s" {
    name = "bulletin_k8s"
}

resource "yandex_vpc_subnet" "k8s_subnet_private" {
    name = "bulletin_k8s"
    zone = var.server_zone
    network_id = yandex_vpc_network.k8s.id
    v4_cidr_blocks = ["10.10.0.0/24"]
    route_table_id = yandex_vpc_route_table.k8s_private.id
}

resource "yandex_vpc_gateway" "k8s_gateway" {
  name = "bulletin-board-nat"

  shared_egress_gateway {}
}

resource "yandex_vpc_route_table" "k8s_private" {
  name       = "bulletin_board_k8s_private"
  network_id = yandex_vpc_network.k8s.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.k8s_gateway.id
  }
}

# Security groups

resource "yandex_vpc_security_group" "k8s" {
  network_id = yandex_vpc_network.k8s.id
  name = "k8s"
  description = "kubernetes network security group"
  folder_id = var.yc_folder_id
}

resource "yandex_vpc_security_group" "mdb" {
  network_id = yandex_vpc_network.k8s.id
  name = "postgresql_app"
  description = "Managed PostgreSQL access security group"
  folder_id = var.yc_folder_id
}

resource "yandex_vpc_security_group_rule" "k8s_self" {
  security_group_binding = yandex_vpc_security_group.k8s.id
  direction              = "ingress"
  description            = "Allow all traffic within the Kubernetes security group"
  protocol               = "ANY"
  from_port              = 0
  to_port                = 65535
  predefined_target      = "self_security_group"
}

resource "yandex_vpc_security_group_rule" "k8s_internal_icmp" {
  security_group_binding = yandex_vpc_security_group.k8s.id
  direction              = "ingress"
  description            = "Allow ICMP from internal cloud networks for node health checks"
  protocol               = "ICMP"
  v4_cidr_blocks         = ["10.0.0.0/8"]
}

resource "yandex_vpc_security_group_rule" "k8s_pod_service_cidrs" {
  security_group_binding = yandex_vpc_security_group.k8s.id
  direction              = "ingress"
  description            = "Allow all traffic from Kubernetes pod and service networks"
  protocol               = "ANY"
  from_port              = 0
  to_port                = 65535
  v4_cidr_blocks         = ["10.20.0.0/16", "10.30.0.0/16"]
}

resource "yandex_vpc_security_group_rule" "k8s_internal_api" {
  security_group_binding = yandex_vpc_security_group.k8s.id
  direction              = "ingress"
  description            = "Allow Kubernetes API access from the worker subnet"
  protocol               = "TCP"
  port                   = 6443
  v4_cidr_blocks         = ["10.10.0.0/24"]
}

resource "yandex_vpc_security_group_rule" "k8s_http" {
  security_group_binding = yandex_vpc_security_group.k8s.id

  direction       = "ingress"
  protocol        = "TCP"
  v4_cidr_blocks  = ["0.0.0.0/0"]
  port            = 80

  description = "HTTP from internet"
}

resource "yandex_vpc_security_group_rule" "k8s_https" {
  security_group_binding = yandex_vpc_security_group.k8s.id

  direction       = "ingress"
  protocol        = "TCP"
  v4_cidr_blocks  = ["0.0.0.0/0"]
  port            = 443

  description = "HTTPS from internet"
}

resource "yandex_vpc_security_group_rule" "k8s_nodeports" {
  security_group_binding = yandex_vpc_security_group.k8s.id
  direction              = "ingress"
  description            = "NodePort range for services published via Network Load Balancer"
  protocol               = "TCP"
  port                   = 30080
  v4_cidr_blocks         = ["0.0.0.0/0"]
}

resource "yandex_vpc_security_group_rule" "k8s_lb_healthchecks" {
  security_group_binding = yandex_vpc_security_group.k8s.id
  direction              = "ingress"
  description            = "Network Load Balancer health checks"
  protocol               = "TCP"
  from_port              = 0
  to_port                = 65535
  predefined_target      = "loadbalancer_healthchecks"
}

resource "yandex_vpc_security_group_rule" "mdb_ingress" {
  security_group_binding = yandex_vpc_security_group.mdb.id

  direction         = "ingress"
  protocol          = "TCP"
  security_group_id = yandex_vpc_security_group.k8s.id
  port              = 6432

  description = "PostgreSQL access from Kubernetes"
}

resource "yandex_vpc_security_group_rule" "k8s_egress" {
  security_group_binding = yandex_vpc_security_group.k8s.id

  direction       = "egress"
  protocol        = "ANY"
  v4_cidr_blocks  = ["0.0.0.0/0"]

  description = "Allow outbound traffic"
}

# Service mdb and mk8s accounts (and monium rights)

resource "yandex_iam_service_account" "k8s" {
  name = "k8s"
  description = "Service Managed kubernetes account"
}

resource "yandex_iam_service_account" "k8s_nodes" {
  name = "k8s-nodes"
  description = "Service Managed kubernetes worker nodes"
}

resource "yandex_resourcemanager_folder_iam_member" "k8s_agent" {
  folder_id = var.yc_folder_id
  role      = "k8s.clusters.agent"
  member    = "serviceAccount:${yandex_iam_service_account.k8s.id}"
}

resource "yandex_resourcemanager_folder_iam_member" "k8s_public_admin" {
  folder_id = var.yc_folder_id
  role      = "vpc.publicAdmin"
  member    = "serviceAccount:${yandex_iam_service_account.k8s.id}"
}

resource "yandex_resourcemanager_folder_iam_member" "k8s_load-balancer_editot" {
  folder_id = var.yc_folder_id
  role      = "load-balancer.editor"
  member    = "serviceAccount:${yandex_iam_service_account.k8s.id}"
}

resource "yandex_resourcemanager_folder_iam_member" "nodes_images_puller" {
  folder_id = var.yc_folder_id
  role      = "container-registry.images.puller"
  member    = "serviceAccount:${yandex_iam_service_account.k8s_nodes.id}"
}

resource "yandex_iam_service_account" "app" {
  name        = "bulletin-board-app"
  description = "Service account for bulletin board application"
}

resource "yandex_resourcemanager_folder_iam_member" "app_storage_editor" {
  folder_id = var.yc_folder_id
  role      = "storage.editor"
  member    = "serviceAccount:${yandex_iam_service_account.app.id}"
}

resource "yandex_resourcemanager_folder_iam_member" "monium_telemetry_writer" {
  folder_id = var.yc_folder_id
  role      = "monium.telemetry.writer"
  member    = "serviceAccount:${yandex_iam_service_account.k8s_nodes.id}"
}

resource "yandex_iam_service_account_static_access_key" "app" {
  service_account_id = yandex_iam_service_account.app.id
  description        = "Static access key for bulletin board S3"
}

# Managed kubernetes cluster

resource "yandex_kubernetes_cluster" "k8s" {
  name = "k8s-cluster"
  description = "Managed kubernetes cluster for bulletin board"

  network_id = yandex_vpc_network.k8s.id

  master {
    zonal {
      zone = var.server_zone
      subnet_id = yandex_vpc_subnet.k8s_subnet_private.id
    }
    public_ip = true
    security_group_ids = [yandex_vpc_security_group.k8s.id]
  }

  service_account_id = yandex_iam_service_account.k8s.id
  node_service_account_id = yandex_iam_service_account.k8s_nodes.id

  release_channel = "STABLE"

  cluster_ipv4_ranges = ["10.20.0.0/16"]
  service_ipv4_range = "10.30.0.0/16"

  depends_on = [
    yandex_resourcemanager_folder_iam_member.k8s_agent,
    yandex_resourcemanager_folder_iam_member.k8s_public_admin,
    yandex_resourcemanager_folder_iam_member.nodes_images_puller
  ]
}

# Managed database cluster

module "yandex_postgresql" {
  source = "github.com/terraform-yc-modules/terraform-yc-postgresql?ref=1.0.2"

  network_id = yandex_vpc_network.k8s.id
  security_groups_ids_list = [yandex_vpc_security_group.mdb.id]

  name        = "bulletin-board-postgresql"
  description = "PostgreSQL cluster for bulletin board application"

  hosts_definition = [
    {
      zone             = var.server_zone
      assign_public_ip = false
      subnet_id        = yandex_vpc_subnet.k8s_subnet_private.id
      resources = {
      resource_preset_id = "s2.micro"
      disk_type_id       = "network-ssd"
      disk_size          = 20
    }
    }
  ]

  postgresql_config = {
    max_connections = 100
  }

  databases = [
    {
      name   = var.db_name
      owner  = var.db_user
      lc_collate = "en_US.UTF-8"
      lc_type    = "en_US.UTF-8"
    }
  ]

  owners = [
    {
      name       = var.db_user
      conn_limit = 15
    }
  ]
}

# Kubernetes node group

resource "yandex_kubernetes_node_group" "workers" {
  cluster_id = yandex_kubernetes_cluster.k8s.id
  name       = "workers"
  version    = var.kubernetes_version

  instance_template {
    platform_id = var.node_platform_id

    resources {
      cores  = var.node_cpu
      memory = var.node_ram
    }

    boot_disk {
      type = "network-ssd"
      size = var.node_disk_size
    }

    network_interface {
      nat        = false
      subnet_ids = [yandex_vpc_subnet.k8s_subnet_private.id]

      security_group_ids = [
        yandex_vpc_security_group.k8s.id
      ]
    }

    scheduling_policy {
      preemptible = false
    }

    container_runtime {
      type = "containerd"
    }
  }

  scale_policy {
    fixed_scale {
      size = var.node_count
    }
  }

  allocation_policy {
    location {
      zone = var.server_zone
    }
  }

  maintenance_policy {
    auto_upgrade = true
    auto_repair  = true
  }

  depends_on = [
    yandex_kubernetes_cluster.k8s
  ]
}

# Application S3

resource "yandex_storage_bucket" "app" {
  bucket = "bulletin-board-s3"
}

# Monium dashboards

data "yandex_compute_instance_group" "k8s_nodes" {
  instance_group_id = yandex_kubernetes_node_group.workers.instance_group_id
}

  # CPU
resource "yandex_monitoring_dashboard" "cpu_dashboard" {
  name        = "nodes-cpu-resource"
  description = "Nodes CPU Usage"
  title       = "CPU Cluster Usage"
  folder_id   = var.yc_folder_id

  parametrization {
    selectors = "project=\"folder__${var.yc_folder_id}\", service=\"__managed-kubernetes__\", cluster_id=\"${yandex_kubernetes_cluster.k8s.id}\""
    parameters {
      id          = "node"
      title       = "Node"
      description = "Choose node for view"
      label_values {
        label_key       = "node"
        selectors       = "project=\"folder__${var.yc_folder_id}\", service=\"__managed-kubernetes__\", cluster_id=\"${yandex_kubernetes_cluster.k8s.id}\""
        folder_id       = var.yc_folder_id
        multiselectable = true
      }
    }
  }

  widgets {
    chart {
      description    = "CPU Nodes Usage"
      title          = "CPU Usage, %"
      display_legend = true

      queries {
        downsampling {
          disabled         = false
          gap_filling      = "GAP_FILLING_NULL"
          grid_aggregation = "GRID_AGGREGATION_AVG"
          max_points       = 100
        }
        target {
          text_mode = true
          query     = <<-EOT
    non_negative_derivative(
      {project="folder__b1g9mu82ledrgsplj3oi",
       service="__managed-kubernetes__",
       name="node.cpu.core_usage_time",
      cluster_id="catb94hlbl601vlkk22u",
       node=~"cl1skqn7bqg42emmrui3-awar"}
    ) / {project="folder__b1g9mu82ledrgsplj3oi",
         service="__managed-kubernetes__",
         name="node.cpu.total_cores",
         cluster_id="catb94hlbl601vlkk22u",
         node=~"cl1skqn7bqg42emmrui3-awar"} * 100
  EOT
        }
      }

      visualization_settings {
        type = "VISUALIZATION_TYPE_LINE"
        yaxis_settings {
          left {
            min         = 0
            title       = "CPU usage, %"
            precision   = 2
            type        = "YAXIS_TYPE_LINEAR"
            unit_format = "UNIT_PERCENT"
          }
        }
      }
    }
    position {
      h = 15
      w = 25
      x = 0
      y = 0
    }
  }
}

  # Memory
resource "yandex_monitoring_dashboard" "memory_dashboard" {
  name        = "nodes-memory-resource"
  description = "Nodes Memory Usage"
  title       = "Memory Cluster Usage"
  folder_id   = var.yc_folder_id

  parametrization {
  selectors = "project=\"folder__${var.yc_folder_id}\", service=\"__managed-kubernetes__\", cluster_id=\"${yandex_kubernetes_cluster.k8s.id}\""
  parameters {
    id          = "node"
    title       = "Node"
    description = "Choose node for view"
    label_values {
      label_key       = "node"
      selectors       = "project=\"folder__${var.yc_folder_id}\", service=\"__managed-kubernetes__\", cluster_id=\"${yandex_kubernetes_cluster.k8s.id}\""
      folder_id       = var.yc_folder_id
      multiselectable = true
    }
  }
}
  # BROKING
  # widgets {
  #   chart {
  #     description    = "Memory Nodes Usage"
  #     title          = "Memory Usage, bytes"
  #     display_legend = true

  #     queries {
  #       downsampling {
  #         disabled         = false
  #         gap_filling      = "GAP_FILLING_NULL"
  #         grid_aggregation = "GRID_AGGREGATION_AVG"
  #         max_points       = 100
  #       }
  #       target {
  #         query = "{name=\"node.memory.used_bytes\", service=\"managed-kubernetes\", cluster_id=\"${yandex_kubernetes_cluster.k8s.id}\", node=~\"$node\"}"
  #       }
  #     }

  #     queries {
  #       downsampling {
  #         disabled         = false
  #         gap_filling      = "GAP_FILLING_NULL"
  #         grid_aggregation = "GRID_AGGREGATION_AVG"
  #         max_points       = 100
  #       }
  #       target {
  #         query = "{name=\"node.memory.total_bytes\", service=\"managed-kubernetes\", cluster_id=\"${yandex_kubernetes_cluster.k8s.id}\", node=~\"$node\"}"
  #       }
  #     }

  #     visualization_settings {
  #       type = "VISUALIZATION_TYPE_LINE"
  #       yaxis_settings {
  #         left {
  #           min         = 0
  #           title       = "Memory, bytes"
  #           precision   = 2
  #           type        = "YAXIS_TYPE_LINEAR"
  #           unit_format = "UNIT_BYTES_IEC_PER_SECOND"
  #         }
  #       }
  #     }
  #   }
  #   position {
  #     h = 50
  #     w = 100
  #     x = 0
  #     y = 0
  #   }
  # }


  widgets {
    chart {
      description    = "CPU Nodes Usage"
      title          = "CPU Usage, %"
      display_legend = true

      queries {
        downsampling {
          disabled         = false
          gap_filling      = "GAP_FILLING_NULL"
          grid_aggregation = "GRID_AGGREGATION_AVG"
          max_points       = 100
        }
        target {
          text_mode = true
          query     = <<-EOT
            A: {project="folder__${var.yc_folder_id}", service="managed-kubernetes", name="node.cpu.core_usage_time", cluster_id="${yandex_kubernetes_cluster.k8s.id}", node="{{node}}"}
            B: {project="folder__${var.yc_folder_id}", service="managed-kubernetes", name="node.cpu.total_cores", cluster_id="${yandex_kubernetes_cluster.k8s.id}", node="{{node}}"}
            C: non_negative_derivative(A) / B / 10
          EOT
        }
      }

      visualization_settings {
        type = "VISUALIZATION_TYPE_LINE"
        yaxis_settings {
          left {
            min         = 0
            title       = "CPU usage, %"
            precision   = 2
            type        = "YAXIS_TYPE_LINEAR"
            unit_format = "UNIT_PERCENT"
          }
        }
      }
    }
    position {
      h = 50
      w = 50
      x = 0
      y = 0
    }
  }
}

  # Available pods
resource "yandex_monitoring_dashboard" "pods_dashboard" {
  name        = "pods-count"
  description = "Pods count"
  title       = "Pods Count"
  folder_id   = var.yc_folder_id

  parametrization {
    selectors = "project=\"folder__${var.yc_folder_id}\", service=\"__managed-kubernetes__\", cluster_id=\"${yandex_kubernetes_cluster.k8s.id}\""
    parameters {
      id          = "namespace"
      title       = "Namespace"
      description = "Choose namespace"
      label_values {
        label_key       = "namespace"
        selectors       = "project=\"folder__${var.yc_folder_id}\", service=\"__managed-kubernetes__\", cluster_id=\"${yandex_kubernetes_cluster.k8s.id}\""
        folder_id       = var.yc_folder_id
        multiselectable = true
      }
    }
  }

  widgets {
    chart {
      description    = "Running pods (current count)"
      title          = "Pods count"
      display_legend = false
      freeze         = "FREEZE_DURATION_HOUR"

      queries {
        downsampling {
          disabled         = false
          gap_filling      = "GAP_FILLING_PREVIOUS"
          grid_aggregation = "GRID_AGGREGATION_LAST"
          max_points       = 1
        }
        target {
          text_mode = true
          query     = <<-EOT
            series_count(
              {project="folder__${var.yc_folder_id}",
              service="__managed-kubernetes__",
              name="pod.memory.used_bytes",
              cluster_id="${yandex_kubernetes_cluster.k8s.id}",
              namespace=~"{{namespace}}"}
            )
          EOT
        }
      }

      visualization_settings {
        type = "VISUALIZATION_TYPE_POINTS"
        yaxis_settings {
          left {
            min         = 0
            title       = "Pods"
            precision   = 0
            type        = "YAXIS_TYPE_LINEAR"
            unit_format = "UNIT_NONE"
          }
        }
      }
    }
    position {
      h = 15
      w = 25
      x = 0
      y = 0
    }
  }
}

resource "yandex_monitoring_dashboard" "application_dashboard" {
  name        = "bulletin-board-application"
  description = "Application latency, server errors, container restarts, and logs"
  title       = "Bulletin Board Application"
  folder_id   = var.yc_folder_id

  widgets {
    chart {
      description    = "Average HTTP request latency from Prometheus histogram sum/count"
      title          = "Average request latency, seconds"
      display_legend = true

      queries {
        downsampling {
          disabled         = false
          gap_filling      = "GAP_FILLING_NULL"
          grid_aggregation = "GRID_AGGREGATION_AVG"
          max_points       = 100
        }
        target {
          text_mode = true
          query     = <<-EOT
            non_negative_derivative({
              project="folder__${var.yc_folder_id}",
              cluster="default",
              service="custom",
              name="app_http_server_requests_seconds_sum"
            }) / non_negative_derivative({
              project="folder__${var.yc_folder_id}",
              cluster="default",
              service="custom",
              name="app_http_server_requests_seconds_count"
            })
          EOT
        }
      }

      visualization_settings {
        type = "VISUALIZATION_TYPE_LINE"
        yaxis_settings {
          left {
            min       = 0
            title     = "Seconds"
            precision = 3
            type        = "YAXIS_TYPE_LINEAR"
            unit_format = "UNIT_NONE"
          }
        }
      }
    }
    position {
      h = 15
      w = 49
      x = 0
      y = 0
    }
  }
  # BROKING
  # widgets {
  #   chart {
  #     description    = "HTTP 5xx responses per second"
  #     title          = "5xx responses / second"
  #     display_legend = true

  #     queries {
  #       downsampling {
  #         disabled         = false
  #         gap_filling      = "GAP_FILLING_NULL"
  #         grid_aggregation = "GRID_AGGREGATION_AVG"
  #         max_points       = 100
  #       }
  #       target {
  #         text_mode = true
  #         query     = <<-EOT
  #           non_negative_derivative({
  #             project="folder__${var.yc_folder_id}",
  #             cluster="default",
  #             service="custom",
  #             name="app_http_server_requests_seconds_count",
  #             status=~"5.."
  #           })
  #         EOT
  #       }
  #     }

  #     visualization_settings {
  #       type = "VISUALIZATION_TYPE_LINE"
  #       yaxis_settings {
  #         left {
  #           min       = 0
  #           title     = "Requests / second"
  #           precision = 2
  #           type        = "YAXIS_TYPE_LINEAR"
  #           unit_format = "UNIT_NONE"
  #         }
  #       }
  #     }
  #   }
  #   position {
  #     h = 15
  #     w = 49
  #     x = 50
  #     y = 0
  #   }
  # }

  # widgets {
  #   chart {
  #     description    = "Cumulative container restart count by pod and container"
  #     title          = "Container restarts"
  #     display_legend = true

  #     queries {
  #       downsampling {
  #         disabled         = false
  #         gap_filling      = "GAP_FILLING_PREVIOUS"
  #         grid_aggregation = "GRID_AGGREGATION_LAST"
  #         max_points       = 100
  #       }
  #       target {
  #         text_mode = true
  #         query     = <<-EOT
  #           {
  #             project="folder__${var.yc_folder_id}",
  #             service="__managed-kubernetes__",
  #             name="container.restart_count",
  #             cluster_id="${yandex_kubernetes_cluster.k8s.id}",
  #             namespace="bulletin-board",
  #             pod=~"bulletin-board-deployment-.*"
  #           }
  #         EOT
  #       }
  #     }

  #     visualization_settings {
  #       type = "VISUALIZATION_TYPE_LINE"
  #       yaxis_settings {
  #         left {
  #           min       = 0
  #           title     = "Restarts"
  #           precision = 0
  #           type        = "YAXIS_TYPE_LINEAR"
  #           unit_format = "UNIT_NONE"
  #         }
  #       }
  #     }
  #   }
  #   position {
  #     h = 15
  #     w = 49
  #     x = 0
  #     y = 16
  #   }
  # }

  widgets {
    text {
      text = "Application logs: https://monium.yandex.cloud"
    }
    position {
      h = 6
      w = 49
      x = 50
      y = 16
    }
  }
}

