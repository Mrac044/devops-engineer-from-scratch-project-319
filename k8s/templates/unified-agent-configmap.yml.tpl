apiVersion: v1
kind: ConfigMap
metadata:
  name: unified-agent-config
  namespace: bulletin-board

data:
  config.yml: |
    routes:
      - input:
          plugin: agent_metrics
          id: agent_metrics_input
          config:
            poll_period: 15s
            namespace: ua
        channel:
          channel_ref:
            name: yc_metrics_channel

      - input:
          plugin: metrics_pull
          id: app_metrics_input
          config:
            url: http://bulletin-board-service:9090/actuator/prometheus
            metric_name_label: my_name
            format:
              prometheus: {}
            poll_period: 15s
            retry_count: 3
            timeout: 5s
            namespace: app
        channel:
          pipe:
            - filter:
                plugin: transform_metric_label
                config:
                  label: name
                  rename_to: thread_pool
          channel_ref:
            name: yc_metrics_channel

      - input:
          plugin: linux_metrics
          id: linux_metrics_input
          config:
            poll_period: 15s
            proc_directory: /var/node_proc
            sys_directory: /var/node_sys
            namespace: sys
            resources:
              cpu: advanced
              memory: advanced
              network: advanced
              storage: advanced
              io: advanced
              kernel: advanced
        channel:
          channel_ref:
            name: yc_metrics_channel

      # - input:
      #     plugin: journald
      #     config:
      #       units:
      #         - myapp.service
      #   channel:
      #     channel_ref: cloud_logging

    channels:
      - name: yc_metrics_channel
        channel:
          pipe:
            - storage_ref:
                name: metrics_storage
          output:
            plugin: yc_metrics
            config:
              folder_id: ${FOLDER_ID}
              iam:
                cloud_meta: {}

      # - name: cloud_logging
      #   channel:
      #     output:
      #       plugin: yc_logs
      #       config:
      #         folder_id: ${FOLDER_ID}
      #         iam:
      #               cloud_meta: {}

    pipes:
      - name: input_metrics
        pipe:
          - storage:
              storage_ref: main

      # - name: input_logs
      #   pipe:
      #     - storage:
      #         storage_ref: main

    storages:
      - name: metrics_storage
        plugin: fs
        config:
          directory: /var/lib/yandex/unified_agent/metrics_storage
          max_partition_size: 100mb
          max_segment_size: 10mb

    status:
      port: "16241"
      host: 0.0.0.0