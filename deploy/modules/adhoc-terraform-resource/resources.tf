# Limitations:
# - does not support updates, only create/deletes
# - renaming/removing resources will NOT trigger resource deletion, so cleanup must be done manually
resource "null_resource" "adhoc_resource" {
  provisioner "local-exec" {
    when = create
    working_dir = path.module
    command = "${var.create_command} ${join(" ", [for k, v in var.triggers: "--${k} '${v}'" if k != "force_recreate_value"])}"
    interpreter = ["bash", "-c"]
  }

  triggers = merge(var.triggers, {destroy_command = var.destroy_command})

  provisioner "local-exec" {
    when = destroy
    working_dir = path.module
    command = "${self.triggers.destroy_command} ${join(" ", [for k, v in self.triggers: "--${k} '${v}'" if k != "destroy_command" && k != "force_recreate_value"])}"
    interpreter = ["bash", "-c"]
  }
}
