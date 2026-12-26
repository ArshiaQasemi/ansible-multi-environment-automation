.PHONY: install-collections inventory-dev syntax-dev syntax-stage syntax-prod

install-collections:
	ansible-galaxy collection install -r requirements.yml -p ./collections

inventory-dev:
	ansible-inventory -i inventories/development/hosts.yml --graph

syntax-dev:
	ansible-playbook -i inventories/development/hosts.yml playbooks/deploy.yml --syntax-check

syntax-stage:
	ansible-playbook -i inventories/staging/hosts.yml playbooks/deploy.yml --syntax-check

syntax-prod:
	ansible-playbook -i inventories/production/hosts.yml playbooks/deploy.yml --syntax-check
