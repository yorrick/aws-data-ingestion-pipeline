#!/usr/bin/env bash

aws s3api create-bucket --bucket $BUCKET --region $TF_VAR_main_region --object-ownership BucketOwnerEnforced --create-bucket-configuration LocationConstraint=$TF_VAR_game_account_region
aws s3api put-public-access-block --bucket $BUCKET --public-access-block-configuration "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"
aws s3api put-bucket-versioning --bucket $BUCKET --versioning-configuration Status=Enabled
# BucketKeyEnabled: Reduce encryption costs by decreasing calls to AWS KMS for new objects in this bucket.
aws s3api put-bucket-encryption --bucket $BUCKET --server-side-encryption-configuration '{"Rules": [{"ApplyServerSideEncryptionByDefault": {"SSEAlgorithm": "aws:kms", "KMSMasterKeyID": "aws/s3"}, "BucketKeyEnabled": true}]}'