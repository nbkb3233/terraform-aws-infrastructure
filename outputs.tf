output "demo_url" {
  value = "http://${aws_lb.demo.dns_name}"
}
output "database_endpoint" {
  value = aws_db_instance.demo.address
}
