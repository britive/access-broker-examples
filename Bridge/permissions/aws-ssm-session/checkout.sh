#!/bin/sh
# Britive permission: checkout
# Recorded shell on an EC2 instance through AWS Systems Manager Session Manager and Bridge. See README.md.
set -eu
exec bsh checkout aws-ssm --method session
