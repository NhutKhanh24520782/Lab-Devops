pipeline {
    agent any

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }
        stage('Build & Test') {
            steps {
                sh 'echo "Running build and unit tests..."'
            }
        }
        stage('Deploy') {
            steps {
                sh 'echo "Deploying artifact to target environment..."'
            }
        }
    }
}