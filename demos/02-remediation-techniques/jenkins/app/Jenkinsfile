// The app's CI in Jenkins (copied into the app repo by create-demo-repo.sh). Jenkins builds main and every
// pull request and reports the result to GitHub as jenkins/mvn-verify. Maven reads through the company
// repository on Nexus (Jenkins-wide settings), so this file stays the same with or without Lightwell.
pipeline {
  agent any
  options {
    timestamps()
    timeout(time: 10, unit: 'MINUTES')
  }
  stages {
    stage('mvn verify') {
      steps {
        sh 'mvn -B -ntp verify'
      }
    }
  }
}
