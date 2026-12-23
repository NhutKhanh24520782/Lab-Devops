# Lab-Devops

```text
This part will be done entirely with Jenkins in Docker
[Implement Jenkins with Docker](https://www.jenkins.io/doc/book/installing/docker/)
```

## Rerequisites

**Minimum hardware requirements:**

```text
    256 MB of RAM

    1 GB of drive space (although 10 GB is a recommended minimum if running Jenkins as a Docker container)
```

**Software requirements:**

| Software | Version | Note |
| --- | --- | --- |
| `Java` | 21 or later | See the Java Requirements page |
| Web browser | | See the Web Browser Compatibility page |
| Windows operating system | | Windows Support Policy |
| For Linux operating system | | Linux Support Policy |
| For servlet containers | | Servlet Container Support Policy |

## Setup and install Jenkins in Docker

Create a bridge network in Docker using the following docker network create command:

```bash
chmod +x setup.sh

source setup.sh
```

Check environment variables before run:

```bash
echo ${IMAGE_NAME}
echo ${TAG}
```

## Run Jenkins

Run image as a container in Docker using the following docker run command

```bash

docker run \
  --name jenkins \
  --restart=on-failure \
  --detach \
  --network jenkins \
  --env DOCKER_HOST=tcp://docker:2376 \
  --env DOCKER_CERT_PATH=/certs/client \
  --env DOCKER_TLS_VERIFY=1 \
  --publish 8080:8080 \
  --publish 50000:50000 \
  --volume jenkins-data:/var/jenkins_home \
  --volume jenkins-docker-certs:/certs/client:ro \
  ${IMAGE_NAME}:${TAG}

```

## Post-installation

### Unlock Jenkins

Browse to [Jenkins]( http://localhost:8080 )

