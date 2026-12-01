FROM python:3.12-slim
WORKDIR /app
COPY gateway/server.py /app/server.py
COPY web-client/dist /app/web
USER 65532:65532
EXPOSE 8080
CMD ["python","-B","/app/server.py"]
