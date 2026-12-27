# Scheduled EC2 Cost-Control and Resource Lifecycle Manager

## Introduction

This project is about managing EC2 instances using scheduled start and stop times. It also checks whether an environment has reached its expiry date and whether it is approved for automatic destruction.

The system uses Terraform to create and manage AWS resources. Bash scripts handle the scheduled operations, and a web dashboard displays the current status of the environments.

## Project objectives

- Create separate EC2 environments using Terraform.
- Start and stop instances according to their schedules.
- Display instance status and schedule information on a dashboard.
- Check expiry dates before allowing resources to be destroyed.
- Require approval before destroying an environment.
- Keep a record of lifecycle operations.

## Tools

- AWS EC2
- Terraform
- AWS CLI
- Bash
- Ansible
- Nginx
- HTML, CSS and JavaScript
- Ubuntu and Cron

## Project structure

The Terraform files, automation scripts, dashboard, documentation and report are kept in separate folders.

## Project status

Initial repository structure has been created. Implementation and testing are in progress.
