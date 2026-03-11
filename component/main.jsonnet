// main template for navidrome
local com = import 'lib/commodore.libjsonnet';
local kap = import 'lib/kapitan.libjsonnet';
local kube = import 'lib/kube.libjsonnet';
local utils = import 'utils.libsonnet';

// The hiera parameters for the component
local inv = kap.inventory();
local params = inv.parameters.navidrome;
local app_name = inv.parameters._instance;

local annotationsNavidrome = {
  'syn.tools/source': 'https://github.com/tegridy-io/component-navidrome.git',
};

local labelsSelector = {
  'app.kubernetes.io/name': 'navidrome',
  'app.kubernetes.io/instance': app_name,
  'app.kubernetes.io/version': params.images.navidrome.tag,
};

local labelsNavidrome = {
  'app.kubernetes.io/managed-by': 'commodore',
  'app.kubernetes.io/part-of': 'syn',
} + labelsSelector;

// Namespace
local namespace = kube.Namespace(params.namespace) {
  metadata+: {
    annotations+: {
      'argocd.argoproj.io/sync-wave': '-10',
    } + com.makeMergeable(std.get(params.namespaceMetadata, 'annotations', {})),
    labels+: {
      'app.kubernetes.io/name': params.namespace,
      'app.kubernetes.io/managed-by': 'commodore',
    } + com.makeMergeable(std.get(params.namespaceMetadata, 'labels', {})),
  },
};

// Persistence Volume Claims
local pvcConfig = kube.PersistentVolumeClaim('navidrome-config') {
  metadata+: {
    annotations: annotationsNavidrome,
    labels: labelsNavidrome,
  },
  spec+: {
    accessModes: [ params.storage.config.mode ],
  },
  storageClass:: params.storage.config.class,
  storage:: params.storage.config.size,
};

local pvcLibrary = kube.PersistentVolumeClaim('navidrome-library') {
  metadata+: {
    annotations: annotationsNavidrome,
    labels: labelsNavidrome,
  },
  spec+: {
    accessModes: [ params.storage.library.mode ],
  },
  storageClass:: params.storage.library.class,
  storage:: params.storage.library.size,
};

// Containers
local containerNavidrome = kube.Container('navidrome') {
  image: '%(registry)s/%(repository)s:%(tag)s' % params.images.navidrome,
  env_:: {
    ND_ENABLESHARING: 'false',
    ND_ENABLETRANSCODINGCONFIG: 'true',
    ND_LOGLEVEL: 'info',
    ND_MUSICFOLDER: '/music',
    ND_PROMETHEUS_ENABLED: 'false',
    ND_SESSIONTIMEOUT: '24h',
    TZ: 'UTC',
  },
  ports_:: {
    http: { containerPort: 4533 },
  },
  resources: params.resources.navidrome,
  securityContext: {
    allowPrivilegeEscalation: false,
    capabilities: { drop: [ 'ALL' ] },
  },
  livenessProbe: {
    tcpSocket: { port: 4533 },
    initialDelaySeconds: 0,
    failureThreshold: 3,
    timeoutSeconds: 1,
    periodSeconds: 10,
  },
  readinessProbe: {
    tcpSocket: { port: 4533 },
    initialDelaySeconds: 0,
    failureThreshold: 3,
    timeoutSeconds: 1,
    periodSeconds: 10,
  },
  startupProbe: {
    tcpSocket: { port: 4533 },
    initialDelaySeconds: 0,
    failureThreshold: 30,
    timeoutSeconds: 1,
    periodSeconds: 5,
  },
  volumeMounts_:: {
    config: {
      mountPath: '/config',
    },
    library: {
      mountPath: '/music',
    },
  },
};

local deployment = kube.Deployment('navidrome') {
  metadata+: {
    annotations: annotationsNavidrome,
    labels: labelsNavidrome,
  },
  spec+: {
    replicas: 1,
    selector: {
      matchLabels: labelsSelector,
    },
    strategy: {
      type: 'Recreate',
    },
    template+: {
      metadata: {
        labels: labelsSelector,
      },
      spec+: {
        serviceAccountName: 'default',
        securityContext: {
          seccompProfile: { type: 'RuntimeDefault' },
        },
        containers_:: {
          default: containerNavidrome,
        },
        volumes_:: {
          config: {
            persistentVolumeClaim: {
              claimName: pvcConfig.metadata.name,
            },
          },
          library: {
            persistentVolumeClaim: {
              claimName: pvcLibrary.metadata.name,
            },
          },
        },
      },
    },
  },
};

local service = kube.Service('navidrome') {
  metadata+: {
    annotations: annotationsNavidrome,
    labels: labelsNavidrome,
  },
  target_pod:: deployment.spec.template,
};

// Define outputs below
{
    '10_pvc': [ pvcConfig, pvcLibrary ],
    '10_service': service,
    '10_deployment': deployment,
}
