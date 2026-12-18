"""Small application used to demonstrate a managed deployment."""
import configparser
import os
import socket

from flask import Flask, jsonify

config = configparser.ConfigParser()
with open(os.environ["APP_CONFIG"], encoding="utf-8") as config_file:
    config.read_file(config_file)
settings = config["app"]
app = Flask(__name__)


@app.get("/")
def index():
    return jsonify(
        hostname=socket.gethostname(),
        version=os.environ.get("APP_VERSION", settings["version"]),
        environment=os.environ.get("APP_ENV", settings["environment"]),
    )


@app.get("/health")
def health():
    return jsonify(status="ok")
