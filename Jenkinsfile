// CI/CD pipeline for the HMD621 monitoring system.
//
// Runs on the remote-docker agent, which is the monitoring host itself, so the
// image is rebuilt in place. The pipeline never deploys: it builds the image
// and validates the Nagios configuration in a throwaway container. The
// deployment stays a manual step of docs/runbooks/server-setup.md.
//
// Policy:
//   * every branch is built and validated;
//   * the production container is never touched;
//   * secrets come from the Jenkins credential store, are written to a
//     temporary file with mode 0600 for the run, and are never printed;
//   * the temporary file is removed after every run, also when the build fails.

pipeline {
  agent { label 'remote-docker' }

  options {
    timestamps()
    disableConcurrentBuilds()
    buildDiscarder(logRotator(numToKeepStr: '20'))
    skipDefaultCheckout()
    timeout(time: 30, unit: 'MINUTES')
  }

  environment {
    COMPOSE_PROJECT = 'hmd621_monitoring'
    COMPOSE_DIR     = 'docker'
    CI_IMAGE        = 'hmd621/nagios-core:ci'
    CERT_IP         = '10.7.99.103'
  }

  stages {
    stage('Checkout') {
      steps {
        script {
          // skipDefaultCheckout() means Jenkins does not export the Git
          // variables to env, so keep the branch from the checkout result for
          // the Telegram notification.
          def scmVars = checkout scm
          env.GIT_BRANCH = scmVars?.GIT_BRANCH ?: ''
        }
      }
    }

    stage('Verify agent') {
      steps {
        sh 'docker version'
        sh 'docker compose version'
        // curl runs on the agent host for the Telegram notification below. The
        // notification is optional, so a missing curl must not block the build.
        sh 'command -v curl || echo "curl is missing on the agent, the Telegram notification will fail"'
      }
    }

    // The secrets are written to a temporary file for the run. The name comes
    // from mktemp, so it is unpredictable, and the file is removed in the post
    // block. The values never reach the workspace, the command line or the log.
    stage('Prepare secrets') {
      steps {
        script {
          env.SECRETS_FILE = sh(script: 'mktemp --tmpdir hmd621-ci-XXXXXX', returnStdout: true).trim()
          withCredentials([
            string(credentialsId: 'NAGIOS_ADMIN_USER_HMD621', variable: 'NAGIOS_ADMIN_USER'),
            string(credentialsId: 'NAGIOS_ADMIN_PASSWORD_HMD621', variable: 'NAGIOS_ADMIN_PASSWORD'),
            string(credentialsId: 'SNMP_RO_COMMUNITY_HMD621', variable: 'SNMP_RO_COMMUNITY')
          ]) {
            withEnv(["SECRETS_FILE=${env.SECRETS_FILE}"]) {
              sh '''
                set -eu
                umask 077
                {
                  printf 'TZ=Europe/Kyiv\\n'
                  printf 'NAGIOS_ADMIN_USER=%s\\n' "$NAGIOS_ADMIN_USER"
                  printf 'NAGIOS_ADMIN_PASSWORD=%s\\n' "$NAGIOS_ADMIN_PASSWORD"
                  printf 'CERT_IP=%s\\n' "$CERT_IP"
                  printf 'SNMP_RO_COMMUNITY=%s\\n' "$SNMP_RO_COMMUNITY"
                } > "$SECRETS_FILE"
              '''
            }
          }
        }
      }
    }

    stage('Validate configuration') {
      steps {
        sh '''
          set -eu
          cd "$COMPOSE_DIR"
          NAGIOS_ENV_FILE="$SECRETS_FILE" NAGIOS_IMAGE="$CI_IMAGE" \\
            docker compose -p "$COMPOSE_PROJECT" config -q
        '''
      }
    }

    stage('Build image') {
      steps {
        sh '''
          set -eu
          cd "$COMPOSE_DIR"
          docker image rm -f "$CI_IMAGE" || true
          NAGIOS_ENV_FILE="$SECRETS_FILE" NAGIOS_IMAGE="$CI_IMAGE" \\
            docker compose -p "$COMPOSE_PROJECT" build
        '''
      }
    }

    // The validation runs in a throwaway container. The mode validate of the
    // entrypoint writes the resource file and runs nagios -v, Apache and the
    // core are not started, so the production container keeps its ports.
    stage('Validate the Nagios configuration') {
      steps {
        sh '''
          set -eu
          cd "$COMPOSE_DIR"
          NAGIOS_ENV_FILE="$SECRETS_FILE" NAGIOS_IMAGE="$CI_IMAGE" \\
            docker compose -p "$COMPOSE_PROJECT" run --rm --no-deps nagios validate
        '''
      }
    }
  }

  post {
    always {
      script {
        // Remove the temporary file with the secrets.
        if (env.SECRETS_FILE) {
          sh "rm -f '${env.SECRETS_FILE}'"
        }

        // Telegram notification about the build result.
        //
        // The bot token and the chat id come from the Jenkins credential store
        // as Secret text credentials with the ids TELEGRAM_TOKEN_HMD621 and
        // CHAT_ID_HMD621. The notification never influences the build result.
        try {
          def result = currentBuild.result ?: 'SUCCESS'
          def icon = result == 'SUCCESS' ? '✅' : (result == 'ABORTED' ? '⚠️' : '❌')
          // Branch: multibranch name, then the checkout result, then Git itself
          def branch = env.BRANCH_NAME ?: env.GIT_BRANCH ?: ''
          if (!branch) {
            try {
              branch = sh(script: "git name-rev --name-only --refs='refs/remotes/*' HEAD 2>/dev/null || true", returnStdout: true).trim()
            } catch (branchError) {
              echo "Could not read the branch name: ${branchError}"
            }
          }
          // Strip refs/heads/, refs/remotes/<remote>/, origin/ and ~N / ^N suffixes
          branch = (branch ?: '').replaceFirst(/^(refs\/)?(heads\/|remotes\/[^\/]+\/|origin\/)/, '').replaceAll(/[~^].*$/, '')
          if (!branch || branch == 'undefined') {
            branch = 'unknown'
          }
          def commit = 'unknown'
          try {
            commit = sh(script: 'git rev-parse --short HEAD', returnStdout: true).trim() ?: 'unknown'
          } catch (gitError) {
            echo "Could not read the commit hash: ${gitError}"
          }
          withCredentials([
            string(credentialsId: 'TELEGRAM_TOKEN_HMD621', variable: 'TELEGRAM_TOKEN_HMD621'),
            string(credentialsId: 'CHAT_ID_HMD621', variable: 'TELEGRAM_CHAT_ID_HMD621')
          ]) {
            withEnv([
              "TELEGRAM_ICON=${icon}",
              "TELEGRAM_JOB=${env.JOB_NAME}",
              "TELEGRAM_BUILD=${env.BUILD_NUMBER}",
              "TELEGRAM_BRANCH=${branch}",
              "TELEGRAM_COMMIT=${commit}",
              "TELEGRAM_RESULT=${result}"
            ]) {
              // The token must not appear in the process arguments, so the
              // request URL is passed to curl through a private config file.
              sh(label: 'Notify Telegram', script: """
                set -eu
                message_file="\$(mktemp)"
                config_file="\$(mktemp)"
                trap 'rm -f "\$message_file" "\$config_file"' EXIT
                chmod 600 "\$config_file"
                printf '%s %s #%s\\nBranch: %s\\nCommit: %s\\nResult: %s\\n' \\
                  "\$TELEGRAM_ICON" "\$TELEGRAM_JOB" "\$TELEGRAM_BUILD" \\
                  "\$TELEGRAM_BRANCH" "\$TELEGRAM_COMMIT" "\$TELEGRAM_RESULT" > "\$message_file"
                printf 'url = "https://api.telegram.org/bot%s/sendMessage"\\ndata-urlencode = "chat_id=%s"\\n' \\
                  "\$TELEGRAM_TOKEN_HMD621" "\$TELEGRAM_CHAT_ID_HMD621" > "\$config_file"
                curl -sS -f --max-time 20 --config "\$config_file" \\
                  --data-urlencode "text@\$message_file"
              """)
            }
          }
        } catch (err) {
          echo "Telegram notification failed: ${err}"
        }
      }
    }
  }
}
