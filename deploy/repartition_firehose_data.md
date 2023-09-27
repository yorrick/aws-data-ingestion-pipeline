
Provision EC2 instance:
 - use launch template "data-migration"
 - no ssh key (we use ssm session manager to connect to the instance, it's much more secure)
 - stop the instance when not in use (ephemeral storage will be lost, but the EBS volume will be preserved, it just needs to be remounted)
 - Start a session with `aws ssm start-session --target <instance-id>`
 - User-data execution can be checked with `sudo cat /var/log/cloud-init.log` and `sudo cat /var/log/cloud-init-output.log`
 - Format and mount the EBS volume (/dev/sdb):
   - `sudo mkfs -t xfs /dev/sdb`
   - `sudo mkdir -p /data/persistent/`
   - `sudo mount /dev/sdb /data/persistent/`
   - `sudo chown -R (id -Gn):(whoami) /data/persistent/`
 - Format and mount the ephemeral storage (/dev/nvme2n1) (this must be done after the instance is stopped):
   - `sudo mkfs -t xfs /dev/nvme2n1`
   - `sudo mkdir -p /data/ephemeral/`
   - `sudo mount /dev/nvme2n1 /data/ephemeral/`
   - `sudo chown -R (id -Gn):(whoami) /data/ephemeral/`


EBS/FS tips:
 - EBS volume size can be increased while being used, using the web console, and then `sudo xfs_growfs -d /data/persistent/` for instance



User data script content:

Install fish:

```
cd /etc/yum.repos.d/
sudo wget --no-check-certificate https://download.opensuse.org/repositories/shells:fish:release:3/CentOS_7/shells:fish:release:3.repo
sudo yum install -y fish util-linux-user findutils parallel htop tmux iotop iftop
sudo chsh -s $(which fish) $(whoami)
# then, logout / login to use fish
```

Install aws cli v2:

```
cd 
curl "https://awscli.amazonaws.com/awscli-exe-linux-aarch64.zip" -o "awscliv2.zip"
unzip awscliv2.zip
sudo ./aws/install
```

Copy data from S3

```
tmux new -s s3-download
export BUCKET_NAME=ember-prod-prod-phxlabs-telemetry
# please note that s3 sync keep file last modified date TAKE A COUPLE HOURS, MAY BE IO BOUND? NOT SURE SINCE FILE NUMBER SEEMS THE LIMITING FACTOR
aws s3 sync --exclude player_state/ --exclude economy/ --exclude codex_updated/ --exclude client_performance/ --exclude quest_update/ --exclude fall_off_map/ s3://$BUCKET_NAME/events-partitioned/ small-events-partitioned/
```

Uncompress the data in the ephemeral storage:

```
# copy data to ephemeral storage (don't re-copy existing files, preserve timestamps) THIS IS VERY FAST
cp -R -n -p persistent/small-events-partitioned/ ephemeral/
# silence citation warning
parallel --citation
# check number of compressed files
find ephemeral/ -type f -name '*.gz' | wc -l

# uncompress the data (parallel decompression) (gunzip preserves timestamps as well) TAKES A COUPLE HOURS, CPU BOUND
find ephemeral/ -name "*.gz" -print0 | parallel -q0 gunzip

# check number of uncompressed files
find ephemeral/ -type f -not -name '*.gz' | wc -l
```



Concatenate data (optional: you can select data just for a slice of time / newer than a certain date):

```
export NEWER_THAN='2023-09-15T15:00:00'
find ephemeral/ -type f -not -name '*.gz' -newermt "$NEWER_THAN" | xargs -I {} bash -c 'cat {} >> ephemeral/all-events-from-'"$NEWER_THAN"'.jsonl'
```



Quality control


```
# sum up the number of events in the partitioned data: 2,752,344,647
                                                       2,749,460,396
find events-partitioned/ -type f -not -name '*.gz' | xargs -I {} wc -l {} >> all-counts.jsonl
cat events-partitioned.counts | tr -s ' ' | cut -d ' ' -f 1 | awk '{Total=Total+$1} END{print "Total is: " Total}'

# compare this with the number of events in cat file
find events-partitioned/ -type f -not -name '*.gz' | xargs -I {} cat {} >> all-data.jsonl
wc -l all-data.jsonl > all-data.jsonl.count  # 2,752,344,647
```


Run data partitioning


```
./liveops_aws_tools/repartition_firehose_data.py partition-events /data/persistent-2/all-data.jsonl /data/persistent-partitioned-data/all-data.jsonl.partitioned/
```

Please note that some events are filtered, so the number of events in the partitioned data will be lower than the number of events in the original data.


sed -n '2749460393,2749460400p'  /data/persistent-2/all-data.jsonl > /data/persistent-2/all-data.jsonl.issue

Error while processing event #2749460396: Extra data: line 1 column 906 (char 905)
Traceback (most recent call last):
  File "/home/ssm-user/liveops-aws-tools/./liveops_aws_tools/repartition_firehose_data.py", line 95, in <module>
    group()
  File "/home/ssm-user/.cache/pypoetry/virtualenvs/phx-liveops-aws-tools-W7OKBUoq-py3.9/lib/python3.9/site-packages/click/core.py", line 1157, in __call__
    return self.main(*args, **kwargs)
  File "/home/ssm-user/.cache/pypoetry/virtualenvs/phx-liveops-aws-tools-W7OKBUoq-py3.9/lib/python3.9/site-packages/click/core.py", line 1078, in main
    rv = self.invoke(ctx)
  File "/home/ssm-user/.cache/pypoetry/virtualenvs/phx-liveops-aws-tools-W7OKBUoq-py3.9/lib/python3.9/site-packages/click/core.py", line 1688, in invoke
    return _process_result(sub_ctx.command.invoke(sub_ctx))
  File "/home/ssm-user/.cache/pypoetry/virtualenvs/phx-liveops-aws-tools-W7OKBUoq-py3.9/lib/python3.9/site-packages/click/core.py", line 1434, in invoke
    return ctx.invoke(self.callback, **ctx.params)
  File "/home/ssm-user/.cache/pypoetry/virtualenvs/phx-liveops-aws-tools-W7OKBUoq-py3.9/lib/python3.9/site-packages/click/core.py", line 783, in invoke
    return __callback(*args, **kwargs)
  File "/home/ssm-user/liveops-aws-tools/./liveops_aws_tools/repartition_firehose_data.py", line 73, in partition_events
    raise e
  File "/home/ssm-user/liveops-aws-tools/./liveops_aws_tools/repartition_firehose_data.py", line 56, in partition_events
    event = json.loads(line.rstrip("\n"))
  File "/usr/lib64/python3.9/json/__init__.py", line 346, in loads
    return _default_decoder.decode(s)
  File "/usr/lib64/python3.9/json/decoder.py", line 340, in decode
    raise JSONDecodeError("Extra data", s, end)
json.decoder.JSONDecodeError: Extra data: line 1 column 906 (char 905)



```
# compress in place
find tmp -type f -name 'repartitioned.*.jsonl' -not -name '*.gz' | parallel gzip {}
# decompress in place
find tmp -type f -name 'repartitioned.*.jsonl.gz' | parallel gunzip {}
```










```
# download the data
aws s3 sync s3://$BUCKET_NAME/events-partitioned-errors/active-partition-count-exceeded/ tmp/raw-data/
# uncompressed the data
cat tmp/raw-data/2023/09/08/*/* | gunzip | jq -r '.rawData' > tmp/raw-data.b64

export OUTPUT_PATH="tmp/repartitioned-data-all-1/"

# partition the data
./liveops_aws_tools/repartition_firehose_data.py partition-events tmp/raw-data.b64 $OUTPUT_PATH

# make sure the data contains the expected number of events
wc -l tmp/raw-data.b64 # 86,812,552
find $OUTPUT_PATH -type f -name 'repartitioned.jsonl' | xargs -I {} cat {} | wc -l  # 86,812,552

# compress the partitioned data
# xargs did not process all the files for some reason...
[//]: # (find $OUTPUT_PATH -type f -name 'repartitioned.jsonl' | xargs -I {} bash -c "gzip -c {} > {}.gz")
# so we use this instead
# TODO use parallel?
find $OUTPUT_PATH -type f -name 'repartitioned.jsonl' | sort > tmp/jsonl.list
./liveops_aws_tools/repartition_firehose_data.py gzip-files-commands tmp/jsonl.list | source


# make sure no files were forgotten
find $OUTPUT_PATH -type f -name 'repartitioned.jsonl' | wc -l  # 29,743
find $OUTPUT_PATH -type f -name 'repartitioned.jsonl.gz' | wc -l  # 

# re-upload the data
aws s3 sync $OUTPUT_PATH/ s3://$BUCKET_NAME/events-partitioned/ --exclude "*" --include '*.gz' --dryrun
```

