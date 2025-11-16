terraform {
  required_providers {
    yandex = {
      source = "yandex-cloud/yandex"
    }
  }
  required_version = ">= 1.5.7"
}

provider "yandex" {
  zone      = var.zone
  folder_id = var.folder_id
}
