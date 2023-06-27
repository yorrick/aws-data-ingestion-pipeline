ARG PYTHON_VERSION
FROM python:$PYTHON_VERSION-slim-bullseye


ENV PATH "/root/.local/bin:$PATH"

RUN set -eux; \
	apt-get update; \
    apt-get install -y git curl zip;

RUN curl -sSL https://install.python-poetry.org | python3 -

RUN curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
RUN unzip awscliv2.zip
RUN ./aws/install
