db = db.getSiblingDB('rodandoando_analytics');

db.createCollection('logs_y_metricas_analiticas', {
  validator: {
    $jsonSchema: {
      bsonType: 'object',
      required: ['tipo', 'region_id', 'fecha_registro', 'contenido_json'],
      properties: {
        tipo: {
          bsonType: 'string',
          description: 'Tipo de registro analítico o log técnico'
        },
        region_id: {
          bsonType: 'int',
          description: '1 = Aguascalientes Zona Norte, 2 = Zona Sur'
        },
        fecha_registro: {
          bsonType: 'date'
        },
        contenido_json: {
          bsonType: 'object',
          description: 'Carga útil semiestructurada del evento o métrica'
        }
      }
    }
  }
});

db.logs_y_metricas_analiticas.createIndex({ tipo: 1, fecha_registro: -1 });
db.logs_y_metricas_analiticas.createIndex({ region_id: 1 });

db.logs_y_metricas_analiticas.insertOne({
  tipo: 'INICIALIZACION_SISTEMA',
  region_id: NumberInt(1),
  fecha_registro: new Date(),
  contenido_json: {
    mensaje: 'Colección logs_y_metricas_analiticas inicializada correctamente',
    version: '1.0'
  }
});