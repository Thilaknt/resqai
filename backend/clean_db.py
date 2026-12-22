import sqlite3

for db_path in ['d:/rapid-response-system/disaster_response_dev.db', 'd:/rapid-response-system/backend/disaster_response_dev.db']:
    conn = sqlite3.connect(db_path)
    c = conn.cursor()
    c.execute('PRAGMA foreign_keys = OFF;')
    
    # 1. Purge volunteers and volunteer skills
    c.execute('DELETE FROM volunteers;')
    c.execute('DELETE FROM volunteer_skills;')
    
    # 2. Recreate responders table to allow NULL agency_id
    c.execute('''
    CREATE TABLE IF NOT EXISTS responders_new (
        id VARCHAR NOT NULL, 
        agency_id VARCHAR, 
        user_id VARCHAR, 
        name VARCHAR NOT NULL, 
        role VARCHAR NOT NULL, 
        status VARCHAR(10) NOT NULL, 
        skills VARCHAR, 
        phone VARCHAR, 
        latitude FLOAT NOT NULL, 
        longitude FLOAT NOT NULL, 
        last_location_update DATETIME NOT NULL, 
        created_at DATETIME NOT NULL, 
        designation TEXT, 
        availability_status VARCHAR(20) DEFAULT 'AVAILABLE', 
        verification_status VARCHAR(20) DEFAULT 'VERIFIED', 
        operating_radius_km FLOAT DEFAULT 5.0, 
        updated_at DATETIME, 
        PRIMARY KEY (id), 
        FOREIGN KEY(agency_id) REFERENCES agencies (id), 
        FOREIGN KEY(user_id) REFERENCES users (id)
    );
    ''')
    
    # Clean old responders table
    c.execute('DROP TABLE IF EXISTS responders;')
    c.execute('ALTER TABLE responders_new RENAME TO responders;')
    
    # Insert exactly ONE ordinary responder
    c.execute('''
        INSERT INTO responders (
            id, agency_id, user_id, name, role, status, skills, phone, 
            latitude, longitude, last_location_update, created_at, designation, 
            availability_status, verification_status, operating_radius_km, updated_at
        ) VALUES (
            '96239d80-0c6a-4644-be4e-fcd384be0138',
            NULL,
            'd485f3bb-5413-4363-86b4-6931072f8666',
            'Authorized Ordinary Responder',
            'RESPONDER',
            'AVAILABLE',
            'FIRST_AID,PERIMETER_WARNING',
            '+917760589665',
            13.2580,
            76.4820,
            datetime('now'),
            datetime('now'),
            'Community First Responder',
            'AVAILABLE',
            'VERIFIED',
            5.0,
            datetime('now')
        );
    ''')
    
    # Clean responder capabilities & locations for others
    c.execute('DELETE FROM responder_capabilities WHERE responder_id != "96239d80-0c6a-4644-be4e-fcd384be0138";')
    c.execute('DELETE FROM responder_locations WHERE responder_id != "96239d80-0c6a-4644-be4e-fcd384be0138";')
    
    # Ensure ordinary responder has safe capabilities
    c.execute('DELETE FROM responder_capabilities;')
    c.execute('''
        INSERT INTO responder_capabilities (id, responder_id, capability, created_at)
        VALUES ('cap-ord-01', '96239d80-0c6a-4644-be4e-fcd384be0138', 'FIRST_AID', datetime('now')),
               ('cap-ord-02', '96239d80-0c6a-4644-be4e-fcd384be0138', 'PERIMETER_WARNING', datetime('now'));
    ''')
    
    # 3. Clean users: remove volunteers, update responder user
    c.execute('DELETE FROM users WHERE role = "VOLUNTEER" OR email = "responder2a.med@resq.ai";')
    c.execute('''
        UPDATE users 
        SET name = "Authorized Ordinary Responder",
            email = "responder@resq.ai",
            phone = "+917760589665",
            role = "RESPONDER"
        WHERE id = "d485f3bb-5413-4363-86b4-6931072f8666";
    ''')
    
    # 4. Clean agencies: exactly two official agencies (Fire and Medical)
    c.execute('''
        UPDATE agencies 
        SET name = "Tiptur Fire & Rescue Command",
            contact_phone = "+919019075061"
        WHERE id = "a977eb48-1bc7-406c-95ff-29b45a4f4bdd";
    ''')
    c.execute('''
        UPDATE agencies 
        SET name = "Tiptur District Hospital Emergency Medical Services",
            contact_phone = "+917975419194"
        WHERE id = "d122622a-310d-4991-893f-6cba581b58f4";
    ''')
    c.execute('DELETE FROM agencies WHERE id NOT IN ("a977eb48-1bc7-406c-95ff-29b45a4f4bdd", "d122622a-310d-4991-893f-6cba581b58f4");')
    
    # 5. Clean volunteer assignments
    c.execute('DELETE FROM assignments WHERE volunteer_id IS NOT NULL;')
    
    c.execute('PRAGMA foreign_keys = ON;')
    conn.commit()
    conn.close()
    print('Cleaned', db_path)
