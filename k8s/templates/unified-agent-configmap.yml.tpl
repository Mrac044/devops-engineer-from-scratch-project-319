apiVersion: v1
kind: ConfigMap
metadata:
  name: unified-agent-config
  namespace: bulletin-board

data:
  default.conf: |
    routes:
      - input:
          plugin: agent_metrics
          config:
            poll_period: 15s
      - input:
          plugin: metrics_pull
          config:
            url: http://app.bulletin-board:9090/actuator/prometheus
            format:
              prometheus: {}
            poll_period: 15s
            retry_count: 3
            retry_delay: 1s
            timeout: 5s
      - input:
          plugin: linux_metrics
          config:
            poll_period: 15s
            proc_directory: "/proc"
            sys_directory: "/sys"
          resources:
            cpu: advanced
            memory: advanced
            network: advanced
            storage: advanced
            io: advanced
            kernel: advanced
    channels:
      output:
          plugin: yc_metrics
          config:
          url: https://monitoring.api.cloud.yandex.net/monitoring/v2/data/write  # необязательный, по умолчанию https://monitoring.api.cloud.yandex.net/monitoring/v2/data/write
          folder_id: ${FOLDER_ID}
          iam:
              cloud_meta: {}