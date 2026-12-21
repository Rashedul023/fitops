// FitOps CI/CD (#660666, #660668, #660669). One job per branch (dev/jenkins/casc.yaml).
//
// Every branch:  changed images -> secret scan -> unit tests -> build once (tag = git SHA) -> Trivy gate (vulns + secrets)
// main only:     push to ECR (role-ci) -> pin DEV to the pushed digests in Git -> verify DEV
//                -> wait for approval -> pin PROD to the SAME digests in Git -> verify PROD
// Flux deploys from Git in both environments; Jenkins never runs kubectl against PROD (DR-25).
// The work is in ci/*.sh, so every step can also be run by hand.
pipeline {
  agent none                                         // the approval wait holds no executor

  options {
    timestamps()
    disableConcurrentBuilds()
    buildDiscarder(logRotator(numToKeepStr: '20'))
    timeout(time: 120, unit: 'MINUTES')
  }

  parameters {
    string(name: 'SERVICES', defaultValue: '',
           description: 'Images to build, space-separated (for example: class-service frontend). Empty = only what changed.')
  }

  environment {
    AWS_REGION         = 'ap-south-1'
    AWS_DEFAULT_REGION = 'ap-south-1'
    CI_ROLE_NAME       = 'trainee-30251-fitops-role-ci'
    TRIVY_CACHE_DIR    = '/var/lib/jenkins/.cache/trivy'
    DEV_URL            = 'http://192.168.56.10'
  }

  stages {
    stage('Build and DEV') {
      agent any
      stages {
        stage('Changed services') {
          steps {
            sh 'rm -rf reports && mkdir -p reports'
            withCredentials([sshUserPrivateKey(credentialsId: 'github-deploy-key', keyFileVariable: 'GIT_KEY')]) {
              script {
                env.BUILD_LIST  = sh(returnStdout: true, script: 'bash ci/changed-services.sh').trim()
                env.RELEASE_TAG = sh(returnStdout: true, script: 'git rev-parse --short=7 HEAD').trim()
              }
            }
            echo "Images in this build: ${env.BUILD_LIST ?: '(none: nothing to build)'}"
          }
        }

        stage('Secret scan') {
          steps { sh 'bash ci/secret-scan.sh' }     // every branch, even with nothing to build (CP3 3.4)
        }

        stage('Unit tests') {
          when { expression { return (env.BUILD_LIST ?: '').trim() != '' } }
          steps { sh 'bash ci/test.sh $BUILD_LIST' }
        }

        stage('Build') {
          when { expression { return (env.BUILD_LIST ?: '').trim() != '' } }
          steps { sh 'bash ci/build.sh $BUILD_LIST' }
        }

        stage('Trivy gate') {
          when { expression { return (env.BUILD_LIST ?: '').trim() != '' } }
          steps { sh 'bash ci/scan.sh $BUILD_LIST' }
        }

        stage('Push to ECR') {
          when {
            allOf {
              branch 'main'
              expression { return (env.BUILD_LIST ?: '').trim() != '' }
            }
          }
          steps {
            withCredentials([usernamePassword(credentialsId: 'aws-ci-user',
                                              usernameVariable: 'AWS_ACCESS_KEY_ID',
                                              passwordVariable: 'AWS_SECRET_ACCESS_KEY')]) {
              sh 'bash ci/push.sh $BUILD_LIST'
            }
            stash name: 'release', includes: 'reports/digests.txt'      // the exact digests for PROD later
            script { env.PUSHED = 'yes' }
          }
        }

        stage('Deploy DEV') {
          when { expression { return env.PUSHED == 'yes' } }
          steps {
            withCredentials([sshUserPrivateKey(credentialsId: 'github-promote-key', keyFileVariable: 'PROMOTE_KEY')]) {
              sh 'bash ci/promote.sh dev reports/digests.txt --commit'
            }
            sh 'bash ci/verify-dev.sh $BUILD_LIST'
          }
        }
      }
      post {
        always {
          archiveArtifacts artifacts: 'reports/**', allowEmptyArchive: true
          sh 'bash ci/cleanup.sh || true'
        }
      }
    }

    stage('Approve PROD') {
      when { expression { return env.PUSHED == 'yes' } }
      steps {
        script {
          timeout(time: 30, unit: 'MINUTES') {
            env.APPROVER = input(message: "Promote ${env.RELEASE_TAG} to PROD? It is running and verified in DEV.",
                                 ok: 'Promote to PROD', submitter: 'admin', submitterParameter: 'APPROVER')
          }
        }
        echo "Approved by ${env.APPROVER}"
      }
    }

    stage('Promote PROD') {
      agent any
      when {
        beforeAgent true
        expression { return env.PUSHED == 'yes' }
      }
      steps {
        sh 'rm -f reports/digests.txt'
        unstash 'release'                                // the SAME digests DEV got
        withCredentials([sshUserPrivateKey(credentialsId: 'github-promote-key', keyFileVariable: 'PROMOTE_KEY')]) {
          sh 'bash ci/promote.sh prod reports/digests.txt --commit'
        }
        withCredentials([usernamePassword(credentialsId: 'aws-ci-user',
                                          usernameVariable: 'AWS_ACCESS_KEY_ID',
                                          passwordVariable: 'AWS_SECRET_ACCESS_KEY')]) {
          sh 'bash ci/verify-prod.sh $BUILD_LIST'
        }
      }
      post {
        always {
          archiveArtifacts artifacts: 'reports/promote-prod.txt, reports/verify-prod.txt', allowEmptyArchive: true
        }
      }
    }
  }
}
