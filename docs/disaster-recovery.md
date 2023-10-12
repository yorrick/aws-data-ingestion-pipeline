# Disaster recovery

## Strategy 

Our first implementation of DR (Disaster Recovery) is Backup and Restore.
Data needed for restore is backed up in a different region.
Data that we generate is easy to re-create with our processing pipeline.
The infrastructure is also easy to re-create, thanks to Terraform.


### RPO (Recovery Point Objective)

RPO=15min (S3 replication lag, “The majority of objects replicate within 15 minutes, but they can sometimes take a couple of hours”)


### RTO (Recovery Time Objective)

RTO=6hours (time to re-create a new environment, restore data and update API endpoints) 


### Details

Protects from: 
 - region failure
 - accidental data deletion

- Data needed to re-create the environment is stored in 
  - S3: raw data files 
    - Region failure: data is replicated in a different region (us-west-2) in a backup bucket
    - Accidental data deletion: deletes in us-west-2 are not allowed (using an Organization SCP). Data replication could be stopped by someone with high privileges, but we would still have the data in us-west-2
  - DynamoDB: model definitions 
    - Region failure: Table is replicated in a different region (us-west-2). 
    - Accidental data deletion: PITR is enabled but this would not prevent us from loosing data if automated backup (generated when deleting a table that has PITR enabled) was deleted as well. Maybe AWS Backups could help us
  - KMS: stored encryption keys for data protection
    - Region failure: Keys are not replicated yet
    - Accidental data deletion: an SCP prevents deletion of keys, in all accounts of the organization
  - Secrets Manager (hash salts for data protection)
    - 

[//]: # ( - AWS Backups service is not interesting for S3 &#40;no cold storage option => expensive&#41;.)

[//]: # ( - The main risk comes from inadvertent deletes in S3)

[//]: # ( - Enabling cross region replication with restrictive bucket policy on deletes should be enough as a short term solution)

[//]: # ( - Mid term solution: replicate DynamoDB data in cross region too + backups for inadvertent delete protection)


### Notes about object locks (could be implemented in the future on backup buckets)

 - Delete markers are replicated to the backup bucket
 - We can still create and delete "delete markers" (soft delete), even if they have been replicated from source bucket 
 - Someone with high privileges could mess with the delete markers in the backup bucket, we would not lose data, but we would potentially either not restore those, or restore data we deleted on purpose 
 - The S3 web UI will not disable the delete button for object versions, but trying to do a permanent delete will fail
 - A "lock until" timestamp is defined on each object when it's replicated (using bucket's default lock retention period), and it's not possible to shorten it, however someone with high privileges could shorten bucket's default lock retention period 


### Notes about source bucket

 - We can permanently delete objects (hard delete), but those will be replicated to backup bucket


## TODO in a subsequent story
 - Think about what would happen were we to lose access to our AWS account (lost root access): we can contact AWS support to get access back.
 - Write documentation on how to retrieve data from backup (use S3 inventory to list files we want to restore, then S3 Batch Operations for restore ?with expedited/standard/bulk? using inventory file, and then for copy to new bucket in frequent access mode, still using same inventory file. Note we'll have to wait for restores to be done with before the copy)
 - Estimate the cost of recovering from backup
