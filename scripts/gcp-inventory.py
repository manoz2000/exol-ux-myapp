#!/usr/bin/env python3
"""Read GCP infrastructure metadata only; never fetch secrets or database rows."""

import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
from datetime import datetime, timezone


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project', required=True)
    parser.add_argument('--account', required=True)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    if args.output.exists():
        parser.error('Output already exists; choose a new file to preserve prior evidence.')

    results = {'project': args.project, 'account': args.account,
               'captured_at': datetime.now(timezone.utc).isoformat(), 'resources': {}, 'errors': {}}

    def read(key, command, fields):
        try:
            result = subprocess.run(
                ['gcloud', *command, '--project', args.project, '--account', args.account,
                 '--quiet', '--format=json(' + fields + ')'],
                capture_output=True, text=True, timeout=90, check=False,
            )
        except (OSError, subprocess.TimeoutExpired) as error:
            results['errors'][key] = type(error).__name__
            return None
        if result.returncode:
            # Do not persist raw CLI diagnostics: they can contain unexpected sensitive details.
            results['errors'][key] = 'Read failed; check login, project, API availability and permissions.'
            return None
        try:
            value = json.loads(result.stdout)
        except json.JSONDecodeError:
            results['errors'][key] = 'CLI returned invalid JSON.'
            return None
        results['resources'][key] = value
        return value

    # Authenticate with a harmless project read before making the larger inventory.
    if read('project', ['projects', 'describe', args.project], 'projectId,projectNumber,name,parent') is None:
        sys.exit('Project read failed. Refresh the specified account login and confirm project access.')

    queries = [
        ('services', ['services', 'list', '--enabled'], 'config.name'),
        ('gke', ['container', 'clusters', 'list'],
         'name,location,network,subnetwork,autopilot,releaseChannel,currentMasterVersion,'
         'workloadIdentityConfig,ipAllocationPolicy,privateClusterConfig.enablePrivateNodes,'
         'privateClusterConfig.enablePrivateEndpoint,networkPolicy,datapathProvider,'
         'nodePools.name,nodePools.config.machineType,nodePools.config.diskSizeGb,'
         'nodePools.config.serviceAccount,nodePools.config.spot,nodePools.autoscaling,'
         'nodePools.initialNodeCount,nodePools.locations'),
        ('networks', ['compute', 'networks', 'list'], 'name,selfLink,autoCreateSubnetworks,peerings,routingConfig'),
        ('subnets', ['compute', 'networks', 'subnets', 'list'],
         'name,region,network,ipCidrRange,secondaryIpRanges,privateIpGoogleAccess,purpose'),
        ('firewalls', ['compute', 'firewall-rules', 'list'],
         'name,network,direction,priority,sourceRanges,destinationRanges,allowed,denied,targetTags,disabled'),
        ('routers', ['compute', 'routers', 'list'], 'name,region,network,nats'),
        ('addresses', ['compute', 'addresses', 'list'], 'name,region,addressType,purpose,status,prefixLength,network'),
        ('repositories', ['artifacts', 'repositories', 'list', '--location=all'], 'name,format,mode'),
        ('buckets', ['storage', 'buckets', 'list'],
         'name,location,storageClass,iamConfiguration,versioning,retentionPolicy'),
        ('service_accounts', ['iam', 'service-accounts', 'list'], 'email,displayName,disabled'),
        ('project_iam', ['projects', 'get-iam-policy', args.project], 'bindings'),
        ('dns_zones', ['dns', 'managed-zones', 'list'], 'name,dnsName,visibility'),
        ('routes', ['compute', 'routes', 'list'],
         'name,network,destRange,priority,nextHopGateway,nextHopIp,nextHopPeering,nextHopVpnTunnel,tags'),
        ('forwarding_rules', ['compute', 'forwarding-rules', 'list'],
         'name,region,IPAddress,IPProtocol,ports,portRange,loadBalancingScheme,network,subnetwork,target,backendService,pscConnectionStatus,serviceDirectoryRegistrations'),
        ('backend_services', ['compute', 'backend-services', 'list'],
         'name,region,protocol,portName,loadBalancingScheme,timeoutSec,connectionDraining,healthChecks,backends,securityPolicy,logConfig,sessionAffinity,localityLbPolicy'),
        ('health_checks', ['compute', 'health-checks', 'list'],
         'name,region,type,checkIntervalSec,timeoutSec,healthyThreshold,unhealthyThreshold,httpHealthCheck,httpsHealthCheck,tcpHealthCheck'),
        ('url_maps', ['compute', 'url-maps', 'list'], 'name,region,defaultService,hostRules,pathMatchers'),
        ('https_proxies', ['compute', 'target-https-proxies', 'list'], 'name,region,urlMap,sslCertificates,certificateMap,sslPolicy,quicOverride'),
        ('ssl_certificates', ['compute', 'ssl-certificates', 'list'], 'name,type,managed,expireTime,subjectAlternativeNames'),
        ('ssl_policies', ['compute', 'ssl-policies', 'list'], 'name,profile,minTlsVersion,customFeatures'),
        ('security_policies', ['compute', 'security-policies', 'list'], 'name,type,rules,adaptiveProtectionConfig,advancedOptionsConfig'),
        ('certificate_manager', ['certificate-manager', 'certificates', 'list', '--location=global'], 'name,managed,sanDnsnames,expireTime,scope'),
        ('certificate_maps', ['certificate-manager', 'maps', 'list'], 'name,gclbTargets'),
        ('build_triggers', ['builds', 'triggers', 'list', '--region=us-central1'],
         'id,name,disabled,filename,serviceAccount,repositoryEventConfig,github,triggerTemplate'),
        ('global_build_triggers', ['builds', 'triggers', 'list', '--region=global'],
         'id,name,disabled,filename,serviceAccount,repositoryEventConfig,github,triggerTemplate'),
        ('secrets_metadata', ['secrets', 'list'], 'name,replication,rotation,expireTime'),
        ('pubsub_topics', ['pubsub', 'topics', 'list'], 'name,messageStoragePolicy,messageRetentionDuration,kmsKeyName,schemaSettings'),
        ('pubsub_subscriptions', ['pubsub', 'subscriptions', 'list'],
         'name,topic,ackDeadlineSeconds,messageRetentionDuration,retainAckedMessages,retryPolicy,deadLetterPolicy,filter,enableMessageOrdering'),
        ('vms', ['compute', 'instances', 'list'],
         'name,zone,machineType,status,networkInterfaces.network,networkInterfaces.subnetwork,serviceAccounts.email,tags,disks.type,disks.diskSizeGb,disks.source'),
    ]
    for key, command, fields in queries:
        print('Reading ' + args.project + ': ' + key, flush=True)
        read(key, command, fields)

    for zone in results['resources'].get('dns_zones', []):
        # TXT can hold verification tokens. Only address/routing record types are captured.
        read('dns_records/' + zone['name'],
             ['dns', 'record-sets', 'list', '--zone', zone['name'], '--filter=type=(A AAAA CNAME NS SOA MX SRV PTR)'],
             'name,type,ttl,rrdatas,routingPolicy')
    for service_account in results['resources'].get('service_accounts', []):
        read('service_account_iam/' + service_account['email'],
             ['iam', 'service-accounts', 'get-iam-policy', service_account['email']], 'bindings')
    for bucket in results['resources'].get('buckets', []):
        read('bucket_config/' + bucket['name'], ['storage', 'buckets', 'describe', 'gs://' + bucket['name']],
             'name,location,storage_class,uniform_bucket_level_access,public_access_prevention,versioning_enabled,lifecycle_config,retention_policy,soft_delete_policy,default_kms_key')
        read('bucket_iam/' + bucket['name'], ['storage', 'buckets', 'get-iam-policy', 'gs://' + bucket['name']], 'bindings')
    for certificate_map in results['resources'].get('certificate_maps', []):
        name = certificate_map['name'].split('/')[-1]
        read('certificate_map_entries/' + name, ['certificate-manager', 'maps', 'entries', 'list', '--map', name],
             'name,hostname,matcher,certificates,state')

    clusters = read('alloydb', ['alloydb', 'clusters', 'list'],
                    'name,databaseVersion,network,networkConfig,pscConfig,automatedBackupPolicy,continuousBackupConfig,encryptionConfig')
    for cluster in clusters or []:
        parts = cluster['name'].split('/')
        if len(parts) != 6 or parts[0] != 'projects' or parts[2] != 'locations' or parts[4] != 'clusters':
            results['errors']['alloydb_instances'] = 'Unexpected AlloyDB resource name.'
            continue
        read('alloydb_instances/' + parts[3] + '/' + parts[5],
             ['alloydb', 'instances', 'list', '--region', parts[3], '--cluster', parts[5]],
             'name,instanceType,machineConfig,availabilityType,readPoolConfig,networkConfig,pscInstanceConfig,databaseFlags')

    args.output.parent.mkdir(parents=True, exist_ok=True)
    descriptor = os.open(args.output, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(descriptor, 'w') as stream:
        json.dump(results, stream, indent=2)
        stream.write('\n')
    print(f'Inventory saved to {args.output}; {len(results["errors"])} incomplete reads.')
    if results['errors']:
        sys.exit(1)


if __name__ == '__main__':
    main()
