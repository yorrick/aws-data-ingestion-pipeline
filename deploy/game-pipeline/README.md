Contains resources to deploy a version of Telemetry POC.



## How to make sure service endpoints work

Service endpoints allow for traffic to be routed directly to AWS's services instead of going through the internet. It's more secure, and decreases egress costs.

1. Create a ec2 bastion host in public subnet
2. Create a ec2 in private subnet
3. Make sure NACL allow SSH traffic in both directions (NACLs are stateless)
4. Make sure associated SGs allow for inbound SSH traffic (SG are stateful and returning traffic will always be authorized)
5. Open a tunnel going through bastion host
```
ssh -i ~/.ssh/phx-yorrick.pem -N ec2-user@<ec2-public-ip-of-instance-sitting-in-public-network> -L 22000:<ec2-private-ip-of-instance-sitting-in-private-network>:22
```
7. Using the tunnel, connect to ec2 instance sitting in private network
```
ssh -i ~/.ssh/phx-yorrick.pem -p 22000 ec2-user@127.0.0.1
```
8. Traceroute should not give you any hops, thus validating that traffic is indeed routed straight to endpoint
```
sudo traceroute -n -T -p 443 s3.ca-central-1.amazonaws.com
traceroute to s3.ca-central-1.amazonaws.com (52.95.145.241), 30 hops max, 60 byte packets
 1  * * *
 2  * * *
 3  * * *
 4  * * *
 5  * * *
 6  * * *
 7  * * *
 8  52.95.145.241  0.229 ms  0.212 ms  0.202 ms
```


