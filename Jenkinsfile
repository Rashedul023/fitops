// FitOps CI (#660666). One job per branch (dev/jenkins/casc.yaml).
//
// Every branch:  find the changed images -> unit tests -> docker build (tag = git SHA) -> Trivy gate
// main only:     push the SAME scanned image to ECR, through role-ci (DR-23)
//
// The work is in ci/*.sh, so every step can also be run by hand in the VM.
pipeline {
  agent any

  options {
    timestamps()
    disableConcurrentBuilds()                        // one build per branch at a time
    buildDiscarder(logRotator(numToKeepStr: '20'))
    timeout(time: 60, unit: 'MINUTES')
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
  }

  stages {
    stage('Changed services') {
      steps {
        sh 'rm -rf reports && mkdir -p reports'
        withCredentials([sshUserPrivateKey(credentialsId: 'github-deploy-key', keyFileVariable: 'GIT_KEY')]) {
          script {
            env.BUILD_LIST = sh(returnStdout: true, script: 'bash ci/changed-services.sh').trim()
          }
        }
        echo "Images in this build: ${env.BUILD_LIST ?: '(none: nothing to build)'}"
      }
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
      }
    }
  }

  post {
    always {
      archiveArtifacts artifacts: 'reports/**', allowEmptyArchive: true   // test output, Trivy reports, digests
      sh 'bash ci/cleanup.sh || true'
    }
  }
}
