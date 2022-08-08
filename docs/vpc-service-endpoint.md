Contains resources to deploy a version of Telemetry API.



## How to make sure service endpoints work

Service endpoints allow for traffic to be routed directly to AWS's services instead of going through the internet. It's more secure, and decreases egress costs.


1. Launch a new Amazon Linux2 EC2 instance in the private subnet that does not allow Internet access.
2. EC2 instance should use a role (instance profile) that has access to SSM (`AmazonEC2RoleforSSM` policy)
3. SSM agent is installed by default on Linux2 EC2 instances.
4. Using SSM Session Manager, create a session for the EC2 instance.
5. Traceroute should not give you any hops, thus validating that traffic is indeed routed straight to endpoint
```
sudo traceroute -n -T -p 443 s3.<region>.amazonaws.com
traceroute to s3.<region>.amazonaws.com (52.95.145.241), 30 hops max, 60 byte packets
 1  * * *
 2  * * *
 3  * * *
 4  * * *
 5  * * *
 6  * * *
 7  * * *
 8  52.95.145.241  0.229 ms  0.212 ms  0.202 ms
```


