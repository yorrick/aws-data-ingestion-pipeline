This is the procedure to delete subnets b and c from dev environments, so we can cut down on costs ($210 => $70 per env)


1. Make sure redshift serverless and airflow are deleted
2. Update current function definition, and remove subnets b and c
3. Re-deploy the same version of the functions (this will create a new lambda version)
   1. python glue_partition_manager_packaging/deploy.py b8ce0b3b2985147e604da6e7a9609b8100db127e
   2. python ingest_app_packaging/deploy.py b8ce0b3b2985147e604da6e7a9609b8100db127e
4. Delete all other lambda versions
5. Update all VPC endpoint to stop using subnets b and c
6. ```game_env apply --var availability_zones '["a"]'``` Plan: 0 to add, 3 to change, 22 to destroy.

