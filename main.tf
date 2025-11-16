resource "yandex_vpc_network" "this" {
  name        = var.network_name
  description = "Primary VPC network"
  labels = {
    env = "lab"
  }
}

resource "yandex_vpc_subnet" "default" {
  name           = "subnet-1"
  zone           = var.zone
  v4_cidr_blocks = var.subnets
  network_id     = yandex_vpc_network.this.id
}

resource "yandex_compute_disk" "boot_disk" {
  name     = "${var.name_prefix}-boot-disk"
  zone     = "ru-central1-a"
  image_id = var.image_id

  type = var.instance_resources.disk.disk_type
  size = var.instance_resources.disk.disk_size
}

resource "yandex_compute_instance" "this" {
  name                      = "${var.name_prefix}-linux-vm"
  allow_stopping_for_update = true
  platform_id               = var.instance_resources.platform_id
  zone                      = var.zone

  resources {
    cores  = var.instance_resources.cores
    memory = var.instance_resources.memory
  }

  boot_disk {
    disk_id = yandex_compute_disk.boot_disk.id
  }

  network_interface {
    subnet_id = yandex_vpc_subnet.default.id
  }
}

resource "yandex_vpc_security_group" "pg" {
  name       = "pg-cluster-lab-sg"
  network_id = yandex_vpc_network.this.id
  labels     = { role = "postgres" }

  ingress {
    description       = "PG cluster from outside"
    protocol          = "TCP"
    port              = 6432
    predefined_target = "self_security_group"
  }

  egress {
    protocol       = "ANY"
    from_port      = 0
    to_port        = 65535
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "yandex_mdb_postgresql_cluster" "pg" {
  name               = "pg-cluster-lab"
  environment        = "PRESTABLE"
  network_id         = yandex_vpc_network.this.id
  security_group_ids = [yandex_vpc_security_group.pg.id]

  config {
    version = "16"

    resources {
      resource_preset_id = "b2.medium"
      disk_type_id       = "network-ssd"
      disk_size          = 20
    }
  }

  host {
    zone      = var.zone
    subnet_id = yandex_vpc_subnet.default.id
  }
}

resource "yandex_mdb_postgresql_database" "db" {
  cluster_id = yandex_mdb_postgresql_cluster.pg.id
  name       = "lab-test-db"
  owner      = "postgres"
  depends_on = [yandex_mdb_postgresql_user.user]
}

resource "yandex_mdb_postgresql_user" "user" {
  cluster_id = yandex_mdb_postgresql_cluster.pg.id
  name       = "postgres"
  password   = "postgres"
}

resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}

resource "yandex_iam_service_account" "bucket" {
  name = "${var.name_prefix}-bucket-sa"
}

resource "yandex_resourcemanager_folder_iam_member" "storage_editor" {
  folder_id = var.folder_id
  role      = "storage.editor"
  member    = "serviceAccount:${yandex_iam_service_account.bucket.id}"
}

resource "yandex_iam_service_account_static_access_key" "this" {
  service_account_id = yandex_iam_service_account.bucket.id
  description        = "static access key for object storage"
}

resource "yandex_storage_bucket" "this" {
  bucket     = "${var.name_prefix}-terraform-s3-bucket-${random_string.suffix.result}"
  access_key = yandex_iam_service_account_static_access_key.this.access_key
  secret_key = yandex_iam_service_account_static_access_key.this.secret_key

  depends_on = [yandex_resourcemanager_folder_iam_member.storage_editor]
}
