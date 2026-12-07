#!/usr/bin/env python3
"""Export selected Kubernetes configuration without credentials or inline application values."""

import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import subprocess
import sys


def sanitize(value):
    if isinstance(value, list):
        return [sanitize(item) for item in value]
    if not isinstance(value, dict):
        return value
    result = {}
    for key, item in value.items():
        if key in ('managedFields', 'uid', 'resourceVersion', 'creationTimestamp', 'status'):
            continue
        if key == 'annotations':
            # Last-applied and arbitrary app annotations can contain whole specs or credentials.
            result[key] = {k: v for k, v in item.items() if k in (
                'iam.gke.io/gcp-service-account', 'networking.gke.io/certmap',
                'networking.gke.io/cert-manager-certs', 'cloud.google.com/neg',
                'cloud.google.com/backend-config', 'kubernetes.io/ingress.class',
                'networking.gke.io/managed-certificates',
            )}
        elif key == 'env':
            result[key] = [dict(name=e.get('name'), **(
                {'valueFrom': sanitize(e['valueFrom'])} if 'valueFrom' in e else {'value': 'REDACTED_INLINE_VALUE'}
            )) for e in item]
        elif key in ('command', 'args'):
            result[key] = ['REDACTED_COMMAND_ARGUMENTS']
        elif key in ('httpHeaders', 'stringData', 'data', 'binaryData'):
            result[key] = 'REDACTED_VALUES'
        else:
            result[key] = sanitize(item)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--kubeconfig', required=True)
    parser.add_argument('--context', required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    if args.output.exists():
        parser.error('Output already exists; use a new path.')
    result = {'context': args.context, 'captured_at': datetime.now(timezone.utc).isoformat(),
              'resources': {}, 'errors': {}, 'redactions': [
                  'No Secret objects fetched.', 'ConfigMaps: metadata and key names only.',
                  'Inline env values, command/args, HTTP headers and arbitrary annotations excluded.',
                  'Not directly applyable: restore destination-specific values and review every resource.',
              ]}
    kinds = ['namespaces', 'deployments', 'statefulsets', 'daemonsets', 'services',
             'serviceaccounts', 'horizontalpodautoscalers', 'poddisruptionbudgets',
             'networkpolicies', 'resourcequotas', 'limitranges', 'persistentvolumeclaims',
             'storageclasses', 'cronjobs', 'ingresses', 'gateways', 'httproutes',
             'gcpgatewaypolicies', 'gcpbackendpolicies', 'healthcheckpolicies',
             'managedcertificates', 'backendconfigs', 'frontendconfigs',
             'roles', 'rolebindings', 'clusterroles', 'clusterrolebindings']
    for kind in kinds:
        print('Reading Kubernetes: ' + kind, flush=True)
        try:
            response = subprocess.run(['kubectl', '--kubeconfig', args.kubeconfig,
                '--context', args.context, '--request-timeout=25s', 'get', kind, '-A', '-o', 'json'],
                capture_output=True, text=True, timeout=35)
            if response.returncode:
                result['errors'][kind] = 'Read failed or resource type not installed; verify access/API discovery.'
                continue
            result['resources'][kind] = sanitize(json.loads(response.stdout))
        except (OSError, subprocess.TimeoutExpired, json.JSONDecodeError) as error:
            result['errors'][kind] = type(error).__name__
    # Only fetch names for ConfigMaps; avoid exporting potentially sensitive values.
    response = subprocess.run(['kubectl', '--kubeconfig', args.kubeconfig,
        '--context', args.context, '--request-timeout=25s', 'get', 'configmaps', '-A', '-o',
        'go-template={{range .items}}{{.metadata.namespace}}/{{.metadata.name}}:{{range $key,$value := .data}} {{$key}}{{end}}{{"\n"}}{{end}}'],
        capture_output=True, text=True, timeout=35)
    if response.returncode:
        result['errors']['configmap_keys'] = 'Read failed.'
    else:
        result['resources']['configmap_keys'] = response.stdout.splitlines()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    fd = os.open(args.output, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, 'w') as stream:
        json.dump(result, stream, indent=2)
        stream.write('\n')
    print(f'Saved {args.output}; {len(result["errors"])} incomplete resource types.')
    return 1 if result['errors'] else 0


if __name__ == '__main__':
    sys.exit(main())
